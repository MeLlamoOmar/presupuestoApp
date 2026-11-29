import Foundation

enum CategoryLifecycleError: LocalizedError {
    case archivedCategory, invalidDestination

    var errorDescription: String? {
        switch self {
        case .archivedCategory: "Restaura la categoría antes de asignarle nuevos movimientos o presupuestos."
        case .invalidDestination: "Elige una categoría activa del mismo tipo, sin subcategorías y fuera del grupo que vas a eliminar."
        }
    }
}

extension FinanceStore {
    func affectedCategories(_ id: UUID) -> [FinanceCategory] {
        let ids = categoryIDs(including: id)
        return data.categories.filter { ids.contains($0.id) }
    }

    func deletionDestinations(for id: UUID) -> [FinanceCategory] {
        guard let source = category(id) else { return [] }
        let excluded = categoryIDs(including: id)
        return selectableCategories(kind: source.kind).filter { !excluded.contains($0.id) }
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

    func deleteCategory(id: UUID, destinationID: UUID? = nil) throws {
        guard category(id) != nil else { throw FinanceStoreError.invalidCategory }
        let ids = categoryIDs(including: id)
        let hasMovements = data.movements.contains { ids.contains($0.categoryID) }
        if hasMovements {
            guard let destinationID, deletionDestinations(for: id).contains(where: { $0.id == destinationID }) else {
                throw CategoryLifecycleError.invalidDestination
            }
        }
        try commit { data in
            if let destinationID {
                for index in data.movements.indices where ids.contains(data.movements[index].categoryID) {
                    data.movements[index].categoryID = destinationID
                }
            }
            data.budgets.removeAll { ids.contains($0.categoryID) }
            data.categories.removeAll { ids.contains($0.id) }
        }
    }

    func budgetCategories(in month: Date, parentID: UUID? = nil, kind: MovementKind) -> [FinanceCategory] {
        data.categories.filter { category in
            guard category.kind == kind && category.parentID == parentID else { return false }
            return !category.isArchived || limit(for: category.id, month: month) != nil ||
                total(kind, in: month, categoryID: category.id) != 0
        }
    }
}
