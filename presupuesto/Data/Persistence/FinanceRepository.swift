import Foundation
import SwiftData

enum FinancePersistenceError: Error {
    case duplicateIdentifiers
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
            return try snapshot(context)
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

    private func synchronize(_ next: FinanceData, context: ModelContext) throws {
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

    // Diff by stable UUID so a single edit doesn't rewrite the entire database.
    private func synchronize<Record: FinanceRecord>(_ values: [Record.Value],
                                                    as type: Record.Type,
                                                    context: ModelContext) throws {
        let ids = Set(values.map(\.id))
        guard ids.count == values.count else { throw FinancePersistenceError.duplicateIdentifiers }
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
