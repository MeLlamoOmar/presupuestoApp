import Foundation

nonisolated enum FinanceChangeError: Error {
    case duplicateIdentifiers, missingRecord
}

// Value changes shared by domain operations and persistence.
nonisolated enum FinanceRecordChange<Value: Identifiable & Equatable> where Value.ID == UUID {
    case insert(Value)
    case update(Value)
    case delete(UUID)

    var id: UUID {
        switch self {
        case .insert(let value), .update(let value): value.id
        case .delete(let id): id
        }
    }

    static func apply(_ changes: [Self], to values: inout [Value]) throws {
        guard !changes.isEmpty else { return }
        var pending: [UUID: Self] = [:]
        for change in changes {
            guard pending.updateValue(change, forKey: change.id) == nil else {
                throw FinanceChangeError.duplicateIdentifiers
            }
        }
        var result: [Value] = []
        result.reserveCapacity(values.count)
        for value in values {
            switch pending.removeValue(forKey: value.id) {
            case .none: result.append(value)
            case .update(let updated): result.append(updated)
            case .delete: break
            case .insert: throw FinanceChangeError.duplicateIdentifiers
            }
        }
        for change in changes {
            switch change {
            case .insert(let value): result.append(value)
            case .update, .delete:
                guard pending[change.id] == nil else { throw FinanceChangeError.missingRecord }
            }
        }
        values = result
    }
}

nonisolated struct FinanceChanges {
    var categories: [FinanceRecordChange<FinanceCategory>] = []
    var movements: [FinanceRecordChange<Movement>] = []
    var budgets: [FinanceRecordChange<BudgetRule>] = []
    var exchangeRate: Decimal?

    var isEmpty: Bool {
        categories.isEmpty && movements.isEmpty && budgets.isEmpty && exchangeRate == nil
    }

    func applying(to data: FinanceData) throws -> FinanceData {
        var next = data
        try FinanceRecordChange.apply(categories, to: &next.categories)
        try FinanceRecordChange.apply(movements, to: &next.movements)
        try FinanceRecordChange.apply(budgets, to: &next.budgets)
        if let exchangeRate { next.usdToDOPRate = exchangeRate }
        return next
    }
}
