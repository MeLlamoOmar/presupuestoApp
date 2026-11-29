import Foundation
import SwiftData

enum FinancePersistenceError: LocalizedError {
    case duplicateIdentifiers, invalidHierarchy, invalidMovementCategory, invalidBudgetCategory, missingRecord

    var errorDescription: String? {
        let reason: String
        switch self {
        case .duplicateIdentifiers: reason = "Hay identificadores duplicados."
        case .invalidHierarchy: reason = "La jerarquía de categorías es inconsistente."
        case .invalidMovementCategory: reason = "Un movimiento tiene una categoría incompatible o inexistente."
        case .missingRecord: reason = "Un registro ya no está disponible."
        case .invalidBudgetCategory: reason = "Un presupuesto tiene una categoría inexistente."
        }
        return reason + " Se ha bloqueado la escritura. Conserva una copia de tus datos para su recuperación."
    }
}

// Value changes shared by domain operations and persistence.
enum FinanceRecordChange<Value: Identifiable & Equatable> where Value.ID == UUID {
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
                throw FinancePersistenceError.duplicateIdentifiers
            }
        }
        var result: [Value] = []
        result.reserveCapacity(values.count)
        for value in values {
            switch pending.removeValue(forKey: value.id) {
            case .none: result.append(value)
            case .update(let updated): result.append(updated)
            case .delete: break
            case .insert: throw FinancePersistenceError.duplicateIdentifiers
            }
        }
        for change in changes {
            switch change {
            case .insert(let value): result.append(value)
            case .update, .delete:
                guard pending[change.id] == nil else { throw FinancePersistenceError.missingRecord }
            }
        }
        values = result
    }
}

struct FinanceChanges {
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

@MainActor
protocol FinanceRepositoryProtocol {
    func load(legacyURL: URL?) throws -> FinanceData
    func apply(_ changes: FinanceChanges) throws
}

@MainActor
final class FinanceRepository: FinanceRepositoryProtocol {
    private let context: ModelContext

    init(container: ModelContainer) {
        context = ModelContext(container)
        context.autosaveEnabled = false
    }

    func load(legacyURL: URL? = nil) throws -> FinanceData {
        do {
            let initialized = try context.fetchCount(FetchDescriptor<FinanceInitialization>()) > 0
            if !initialized {
                let initial = try LegacyFinanceImporter.read(from: legacyURL)
                    ?? FinanceData(categories: DefaultCategories.make())
                // Import and marker commit together; leave the original JSON intact.
                try synchronize(initial, context: context)
                context.insert(FinanceInitialization())
                try context.save()
            }
            let loaded = try snapshot(context)
            try validate(loaded)
            return loaded
        } catch {
            context.rollback()
            throw error
        }
    }

    func apply(_ changes: FinanceChanges) throws {
        guard !changes.isEmpty else { return }
        do {
            try apply(changes.categories, position: \StoredCategory.position) { ids in
                FetchDescriptor(predicate: #Predicate<StoredCategory> { ids.contains($0.id) })
            }
            try apply(changes.movements, position: \StoredMovement.position) { ids in
                FetchDescriptor(predicate: #Predicate<StoredMovement> { ids.contains($0.id) })
            }
            try apply(changes.budgets, position: \StoredBudgetRule.position) { ids in
                FetchDescriptor(predicate: #Predicate<StoredBudgetRule> { ids.contains($0.id) })
            }
            if let rate = changes.exchangeRate {
                let key = StoredExchangeRate.defaultKey
                let descriptor = FetchDescriptor(predicate: #Predicate<StoredExchangeRate> { $0.key == key })
                if let stored = try context.fetch(descriptor).first {
                    if stored.rate != rate { stored.rate = rate }
                } else {
                    context.insert(StoredExchangeRate(rate: rate))
                }
            }
            if context.hasChanges { try context.save() }
        } catch {
            context.rollback()
            throw error
        }
    }

    private func apply<Record: FinanceRecord>(
        _ changes: [FinanceRecordChange<Record.Value>],
        position: KeyPath<Record, Int>,
        descriptor: ([UUID]) -> FetchDescriptor<Record>
    ) throws {
        guard !changes.isEmpty else { return }
        let ids = changes.map(\.id)
        guard Set(ids).count == ids.count else { throw FinancePersistenceError.duplicateIdentifiers }

        // Bound the number of predicate arguments even for transfers with a long history.
        var existing: [UUID: Record] = [:]
        for start in stride(from: 0, to: ids.count, by: 400) {
            let batch = Array(ids[start..<min(start + 400, ids.count)])
            for record in try context.fetch(descriptor(batch)) {
                existing[record.id] = record
            }
        }

        var lastPosition: Int?
        if changes.contains(where: { if case .insert = $0 { true } else { false } }) {
            var tail = FetchDescriptor<Record>(sortBy: [SortDescriptor(position, order: .reverse)])
            tail.fetchLimit = 1
            lastPosition = try context.fetch(tail).first?.position ?? -1
        }
        for change in changes {
            switch change {
            case .insert(let value):
                guard existing[value.id] == nil else { throw FinancePersistenceError.duplicateIdentifiers }
                let position = (lastPosition ?? -1) + 1
                context.insert(Record(value: value, position: position))
                lastPosition = position
            case .update(let value):
                guard let record = existing[value.id] else { throw FinancePersistenceError.missingRecord }
                if record.value != value { record.apply(value) }
            case .delete(let id):
                guard let record = existing[id] else { throw FinancePersistenceError.missingRecord }
                context.delete(record)
            }
        }
    }

    // Explicit bulk replacement for fixture and preview setup. User operations use apply.
    func replaceSnapshot(_ data: FinanceData) throws {
        do {
            try synchronize(data, context: context)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private func snapshot(_ context: ModelContext) throws -> FinanceData {
        FinanceData(
            categories: try context.fetch(FetchDescriptor<StoredCategory>(
                sortBy: [SortDescriptor(\.position)])).map(\.value),
            movements: try context.fetch(FetchDescriptor<StoredMovement>(
                sortBy: [SortDescriptor(\.position)])).map(\.value),
            budgets: try context.fetch(FetchDescriptor<StoredBudgetRule>(
                sortBy: [SortDescriptor(\.position)])).map(\.value),
            usdToDOPRate: try context.fetch(FetchDescriptor<StoredExchangeRate>()).first?.rate
        )
    }

    private func validate(_ data: FinanceData) throws {
        var categories: [UUID: FinanceCategory] = [:]
        for category in data.categories {
            guard categories.updateValue(category, forKey: category.id) == nil else {
                throw FinancePersistenceError.duplicateIdentifiers
            }
        }
        guard Set(data.movements.map(\.id)).count == data.movements.count,
              Set(data.budgets.map(\.id)).count == data.budgets.count else {
            throw FinancePersistenceError.duplicateIdentifiers
        }
        for child in data.categories {
            guard let parentID = child.parentID else { continue }
            guard let parent = categories[parentID], parent.parentID == nil, parent.kind == child.kind,
                  !parent.isArchived || child.isArchived else { throw FinancePersistenceError.invalidHierarchy }
        }
        for movement in data.movements where categories[movement.categoryID]?.kind != movement.kind {
            throw FinancePersistenceError.invalidMovementCategory
        }
        for budget in data.budgets where categories[budget.categoryID] == nil {
            throw FinancePersistenceError.invalidBudgetCategory
        }
    }

    private func synchronize(_ next: FinanceData, context: ModelContext) throws {
        try validate(next)
        try synchronize(next.categories, as: StoredCategory.self, context: context)
        try synchronize(next.movements, as: StoredMovement.self, context: context)
        try synchronize(next.budgets, as: StoredBudgetRule.self, context: context)
        let rates = try context.fetch(FetchDescriptor<StoredExchangeRate>())
        if let rate = next.usdToDOPRate {
            if let stored = rates.first {
                if stored.rate != rate { stored.rate = rate }
            } else {
                context.insert(StoredExchangeRate(rate: rate))
            }
        } else {
            for rate in rates { context.delete(rate) }
        }
    }

    // Bulk synchronization keeps explicit snapshot order for imports and fixtures.
    private func synchronize<Record: FinanceRecord>(_ values: [Record.Value],
                                                    as type: Record.Type,
                                                    context: ModelContext) throws {
        let ids = Set(values.map(\.id))
        let records = try context.fetch(FetchDescriptor<Record>())
        var existing: [UUID: Record] = [:]
        for record in records {
            if ids.contains(record.id) {
                existing[record.id] = record
            } else {
                context.delete(record)
            }
        }
        for (position, value) in values.enumerated() {
            if let record = existing[value.id] {
                if record.value != value { record.apply(value) }
                if record.position != position { record.position = position }
            } else {
                context.insert(Record(value: value, position: position))
            }
        }
    }
}
