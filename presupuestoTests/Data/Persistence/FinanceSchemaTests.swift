import Foundation
import SwiftData
import Testing

@Suite("Compatibilidad del esquema SwiftData")
@MainActor
struct FinanceSchemaTests {
    @Test
    func opensPreviousUnversionedStoreAndWritesWithoutLosingRecords() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("previous.store")
        let category = FinanceCategory(name: "Histórica", kind: .expense, symbol: "tag")
        let movement = Movement(kind: .expense, amount: decimal("18.75"), date: TestDates.date(),
                                categoryID: category.id, note: "Legado")
        let east = TestDates.calendar(timeZone: "Pacific/Kiritimati")
        let rule = BudgetRule(categoryID: category.id, month: TestDates.date(2024, 1, calendar: east),
                              limit: 180, firstHalfAmount: 1, secondHalfAmount: 2,
                              currencyCode: "USD", exchangeRate: 60,
                              endsBefore: TestDates.date(2024, 3, calendar: east))
        let previous = FinanceData(categories: [category], movements: [movement], budgets: [rule], usdToDOPRate: 65)
        do {
            // Same entity definitions and initializer as the app used before versioning.
            let schema = Schema([StoredCategory.self, StoredMovement.self, StoredBudgetRule.self,
                                 FinanceInitialization.self, StoredExchangeRate.self])
            let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schema, configurations: [configuration])
            let context = ModelContext(container)
            context.insert(StoredCategory(value: category, position: 0))
            context.insert(StoredMovement(value: movement, position: 0))
            context.insert(StoredBudgetRule(value: rule, position: 0))
            context.insert(StoredExchangeRate(rate: 65))
            context.insert(FinanceInitialization())
            try context.save()
        }
        do {
            let container = try FinancePersistence.makeContainer(url: url)
            let repository = FinanceRepository(container: container)
            #expect(container.schema.version == Schema.Version(1, 0, 0))
            #expect(try repository.load() == previous)
            let store = FinanceStore(repository: repository)
            #expect(store.budget(for: category.id, month: TestDates.storeDate()) == rule)
            try store.setExchangeRate(70)
        }
        let reopened = try FinancePersistence.makeContainer(url: url)
        let after = try FinanceRepository(container: reopened).load()
        var expected = previous
        expected.usdToDOPRate = 70
        #expect(after == expected)
        #expect(try ModelContext(reopened).fetchCount(FetchDescriptor<FinanceInitialization>()) == 1)
    }
}
