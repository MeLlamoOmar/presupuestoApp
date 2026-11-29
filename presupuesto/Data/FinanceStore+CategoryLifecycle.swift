import Foundation

enum CategoryLifecycleError: LocalizedError {
    case archivedCategory, hasDependencies

    var errorDescription: String? {
        switch self {
        case .archivedCategory: "Restaura la categoría antes de asignarle nuevos movimientos o presupuestos."
        case .hasDependencies: "Solo se pueden eliminar categorías sin movimientos, presupuestos ni subcategorías. Archívala para conservar su historial."
        }
    }
}

extension FinanceStore {
    func hasDirectHistory(_ id: UUID) -> Bool {
        data.movements.contains { $0.categoryID == id } || data.budgets.contains { $0.categoryID == id }
    }

    func hasDeletionDependencies(_ id: UUID) -> Bool {
        hasDirectHistory(id) || !children(of: id).isEmpty
    }

    func archiveCategory(id: UUID, now: Date = Date()) throws {
        guard let source = category(id), !source.isArchived else { throw FinanceStoreError.invalidCategory }
        let ids = categoryIDs(including: id)
        let batch = UUID()
        let currentMonth = MonthCalendar.startOfMonth(now)
        guard let nextMonth = Calendar.current.date(byAdding: .month, value: 1, to: currentMonth) else {
            throw FinanceStoreError.invalidBudgetAmount
        }
        try commit { data in
            // Previously archived children keep their original batch and won't be restored with this group.
            let newlyArchived = Set(data.categories.filter { ids.contains($0.id) && !$0.isArchived }.map(\.id))
            for index in data.categories.indices where newlyArchived.contains(data.categories[index].id) {
                data.categories[index].archivedAt = now
                data.categories[index].archiveBatchID = batch
            }
            for index in data.budgets.indices where newlyArchived.contains(data.budgets[index].categoryID) {
                data.budgets[index].endsBefore = min(data.budgets[index].endsBefore ?? nextMonth, nextMonth)
            }
        }
    }

    func restoreCategory(id: UUID) throws {
        guard let source = category(id), source.isArchived else { throw FinanceStoreError.invalidCategory }
        var ids: Set<UUID> = [id]
        if source.parentID == nil, let batch = source.archiveBatchID {
            ids.formUnion(children(of: id).filter { $0.archiveBatchID == batch }.map(\.id))
        }
        if let parentID = source.parentID { ids.insert(parentID) }
        try commit { data in
            for index in data.categories.indices where ids.contains(data.categories[index].id) {
                data.categories[index].archivedAt = nil
                data.categories[index].archiveBatchID = nil
            }
            // Budget end dates remain unchanged. Planning again is always explicit.
        }
    }

    func deleteCategory(id: UUID) throws {
        guard category(id) != nil else { throw FinanceStoreError.invalidCategory }
        guard !hasDeletionDependencies(id) else { throw CategoryLifecycleError.hasDependencies }
        try commit { $0.categories.removeAll { $0.id == id } }
    }

    func budgetCategories(in month: Date, parentID: UUID? = nil, kind: MovementKind) -> [FinanceCategory] {
        data.categories.filter { category in
            guard category.kind == kind && category.parentID == parentID else { return false }
            return !category.isArchived || limit(for: category.id, month: month) != nil ||
                total(kind, in: month, categoryID: category.id) != 0
        }
    }
}
