import Foundation
import SwiftData

enum FinancePersistenceError: LocalizedError {
    case duplicateIdentifiers, invalidHierarchy, invalidMovementCategory, invalidBudgetCategory

    var errorDescription: String? {
        let reason: String
        switch self {
        case .duplicateIdentifiers: reason = "Hay identificadores duplicados."
        case .invalidHierarchy: reason = "La jerarquía de categorías es inconsistente."
        case .invalidMovementCategory: reason = "Un movimiento tiene una categoría incompatible o inexistente."
        case .invalidBudgetCategory: reason = "Un presupuesto tiene una categoría inexistente."
        }
        return reason + " Se ha bloqueado la escritura. Conserva una copia de tus datos para su recuperación."
    }
}

@MainActor
final class FinanceRepository {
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

    func save(_ data: FinanceData) throws {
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
