import Foundation
import SwiftData
import Testing

@Suite("FinanceStore: errores de persistencia")
@MainActor
struct FinanceStorePersistenceFailureTests {
    @Test
    func failedCommitDoesNotPublishAndRepositoryRollsBackPartialChanges() throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        let movement = fixture.movement(category: category)
        try fixture.store.saveMovement(movement)
        let before = fixture.store.data

        // Invalid snapshots must never be published or persisted.
        #expect(throws: FinancePersistenceError.self) {
            try fixture.store.commit {
                $0.categories[0].name = "No debe persistir"
                $0.movements.append(movement)
            }
        }

        #expect(fixture.store.data == before)
        #expect(try fixture.repository.load() == before)
        #expect(try FinanceRepository(container: fixture.container).load() == before)
        try fixture.store.renameCategory(id: category.id, name: "Recuperada")
        #expect(try fixture.repository.load().categories.first?.name == "Recuperada")
    }

    @Test
    func readOnlyContainerSaveFailurePreservesLoadedAndPersistedData() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("readonly.store")
        let category = FinanceCategory(name: "Original", kind: .expense, symbol: "tag")
        let original = FinanceData(categories: [category], budgets: [
            BudgetRule(categoryID: category.id, month: TestDates.storeDate(), limit: 100)
        ])
        do {
            let writable = try FinancePersistence.makeContainer(url: url)
            let repository = FinanceRepository(container: writable)
            _ = try repository.load()
            try repository.save(original)
        }
        // A read-only in-memory configuration cannot create its backing store.
        // Open an existing isolated disk store to exercise an actual save error.
        let container = try FinancePersistence.makeContainer(url: url, allowsSave: false)
        let store = FinanceStore(repository: FinanceRepository(container: container))
        let before = store.data

        #expect(store.loadError == nil)
        #expect(before == original)
        #expect(throws: (any Error).self) {
            try store.archiveCategory(id: category.id, now: TestDates.storeDate())
        }

        #expect(store.data == before)
        #expect(try FinanceRepository(container: container).load() == original)
    }

    @Test
    func unavailableStoreRejectsWrites() {
        let store = FinanceStore(unavailable: "Error simulado")
        let before = store.data
        #expect(throws: (any Error).self) { try store.setExchangeRate(60) }
        #expect(store.loadError == "Error simulado")
        #expect(store.data == before)
    }
}
