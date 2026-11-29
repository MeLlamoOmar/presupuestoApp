import Foundation
import SwiftData
import Testing

@Suite("LegacyFinanceImporter: conservación del JSON anterior")
@MainActor
struct LegacyFinanceImporterTests {
    @Test
    func importsLegacyJSONOnceAndPreservesOriginalBytes() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("finanzas.json")
        let category = FinanceCategory(name: "Legado", kind: .expense, symbol: "tag")
        let data = FinanceData(categories: [category],
                               movements: [Movement(kind: .expense, amount: decimal("12.34"),
                                                    date: TestDates.storeDate(), categoryID: category.id, note: "Legado")],
                               budgets: [BudgetRule(categoryID: category.id, month: TestDates.storeDate(), limit: 100)])
        let original = try JSONEncoder().encode(data)
        try original.write(to: url)
        let container = try FinancePersistence.makeContainer(inMemory: true)
        let repository = FinanceRepository(container: container)

        let imported = try repository.load(legacyURL: url)
        try repository.save(FinanceData())
        let loadedAgain = try FinanceRepository(container: container).load(legacyURL: url)

        #expect(imported == data)
        #expect(loadedAgain == FinanceData())
        #expect(try Data(contentsOf: url) == original)
    }

    @Test
    func malformedJSONDoesNotSeedOrMarkInitializationAndCanBeRetried() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("finanzas.json")
        let malformed = Data("{malformed".utf8)
        try malformed.write(to: url)
        let container = try FinancePersistence.makeContainer(inMemory: true)
        let repository = FinanceRepository(container: container)

        #expect(throws: DecodingError.self) { _ = try repository.load(legacyURL: url) }
        let store = FinanceStore(repository: repository, legacyURL: url)

        #expect(store.loadError != nil)
        #expect(store.data == FinanceData())
        #expect(try Data(contentsOf: url) == malformed)
        let context = ModelContext(container)
        #expect(try context.fetchCount(FetchDescriptor<FinanceInitialization>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<StoredCategory>()) == 0)
        let repaired = FinanceData(categories: [FinanceCategory(name: "Reparada", kind: .expense, symbol: "tag")])
        try JSONEncoder().encode(repaired).write(to: url)
        #expect(try repository.load(legacyURL: url) == repaired)
    }

    @Test
    func missingFileAndNilURLAreTreatedAsNewInstallations() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let missing = directory.appendingPathComponent("missing.json")
        #expect(try LegacyFinanceImporter.read(from: nil) == nil)
        #expect(try LegacyFinanceImporter.read(from: missing) == nil)
        let container = try FinancePersistence.makeContainer(inMemory: true)
        let loaded = try FinanceRepository(container: container).load(legacyURL: missing)
        #expect(!loaded.categories.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: missing.path))
    }

    @Test("Caracterización: el repositorio admite referencias de categoría inexistentes")
    func legacyOrphanMovementIsCurrentlyLoadedWithoutReferentialValidation() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("finanzas.json")
        let movement = Movement(kind: .expense, amount: 10, date: TestDates.storeDate(),
                                categoryID: UUID(), note: "Huérfano")
        try JSONEncoder().encode(FinanceData(movements: [movement])).write(to: url)
        let container = try FinancePersistence.makeContainer(inMemory: true)
        let loaded = try FinanceRepository(container: container).load(legacyURL: url)
        let store = FinanceStore(repository: FinanceRepository(container: container))
        #expect(loaded.movements == [movement])
        #expect(store.category(movement.categoryID) == nil)
        #expect(store.total(.expense, in: TestDates.storeDate()) == 10)
    }
}
