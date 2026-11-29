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
        let ids = Set([id] + children(of: id).map(\.id))
        let batch = UUID()
        let currentMonth = MonthCalendar.startOfMonth(now)
        guard let nextMonth = Calendar.current.date(byAdding: .month, value: 1, to: currentMonth) else {
            throw FinanceStoreError.invalidBudgetAmount
        }
        var changes = FinanceChanges()
        // Previously archived children keep their original batch.
        let newlyArchived = Set(data.categories.filter { ids.contains($0.id) && !$0.isArchived }.map(\.id))
        for var category in data.categories where newlyArchived.contains(category.id) {
            category.archivedAt = now
            category.archiveBatchID = batch
            changes.categories.append(.update(category))
        }
        for var budget in data.budgets where newlyArchived.contains(budget.categoryID) {
            let end = min(budget.endsBefore ?? nextMonth, nextMonth)
            if budget.endsBefore != end {
                budget.endsBefore = end
                changes.budgets.append(.update(budget))
            }
        }
        try commit(changes)
    }

    func restoreCategory(id: UUID) throws {
        guard let source = category(id), source.isArchived else { throw FinanceStoreError.invalidCategory }
        var ids: Set<UUID> = [id]
        if source.parentID == nil, let batch = source.archiveBatchID {
            ids.formUnion(children(of: id).filter { $0.archiveBatchID == batch }.map(\.id))
        }
        if let parentID = source.parentID { ids.insert(parentID) }
        var changes = FinanceChanges()
        for var category in data.categories where ids.contains(category.id) &&
            (category.archivedAt != nil || category.archiveBatchID != nil) {
            category.archivedAt = nil
            category.archiveBatchID = nil
            changes.categories.append(.update(category))
        }
        // Budget end dates remain unchanged. Planning again is always explicit.
        try commit(changes)
    }

    func deleteCategory(id: UUID) throws {
        guard category(id) != nil else { throw FinanceStoreError.invalidCategory }
        guard !hasDeletionDependencies(id) else { throw CategoryLifecycleError.hasDependencies }
        try commit(FinanceChanges(categories: [.delete(id)]))
    }

    func budgetCategories(in month: Date, parentID: UUID? = nil, kind: MovementKind) -> [FinanceCategory] {
        data.categories.filter { category in
            guard category.kind == kind && category.parentID == parentID else { return false }
            return !category.isArchived || limit(for: category.id, month: month) != nil ||
                total(kind, in: month, categoryID: category.id) != 0
        }
    }
}
