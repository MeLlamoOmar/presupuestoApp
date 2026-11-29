import Foundation
import SwiftData
import Testing

@Suite("FinanceStore: errores de persistencia")
@MainActor
struct FinanceStorePersistenceFailureTests {
    @Test
    func movementEditsSendOnlyTargetedChangesAndSkipNoOps() throws {
        let category = FinanceCategory(name: "Comida", kind: .expense, symbol: "fork.knife")
        let repository = InMemoryFinanceRepository(data: FinanceData(categories: [category]))
        let store = FinanceStore(repository: repository)
        var movement = Movement(kind: .expense, amount: 10, date: TestDates.storeDate(),
                                categoryID: category.id, note: "")
        try store.saveMovement(movement)
        try store.saveMovement(movement)
        movement.amount = 20
        try store.saveMovement(movement)
        try store.deleteMovement(id: movement.id)
        try store.deleteMovement(id: movement.id)

        #expect(repository.batches.count == 3)
        #expect(repository.batches.allSatisfy {
            $0.categories.isEmpty && $0.budgets.isEmpty && $0.exchangeRate == nil
        })
        let operations = repository.batches.flatMap(\.movements)
        try #require(operations.count == 3)
        guard case .insert(let inserted) = operations[0],
              case .update(let edited) = operations[1],
              case .delete(let deleted) = operations[2] else {
            Issue.record("Expected insert, update and delete")
            return
        }
        #expect(inserted.amount == 10)
        #expect(edited == movement)
        #expect(deleted == movement.id)
        #expect(repository.data == store.data)
    }

    @Test
    func failedTransferDoesNotPublishAnyPartOfBatch() throws {
        let category = FinanceCategory(name: "Comida", kind: .expense, symbol: "fork.knife")
        let movement = Movement(kind: .expense, amount: 10, date: TestDates.storeDate(),
                                categoryID: category.id, note: "")
        let rule = BudgetRule(categoryID: category.id, month: TestDates.storeDate(), limit: 100)
        let original = FinanceData(categories: [category], movements: [movement], budgets: [rule])
        let repository = InMemoryFinanceRepository(data: original)
        let store = FinanceStore(repository: repository)
        repository.failWrites = true

        #expect(throws: CocoaError.self) {
            try store.createCategory(name: "Hijo", kind: .expense, parentID: category.id,
                                     transferHistoryToGeneral: true)
        }

        let batch = try #require(repository.batches.first)
        #expect(repository.batches.count == 1)
        #expect(batch.categories.count == 2)
        #expect(batch.movements.count == 1)
        #expect(batch.budgets.count == 1)
        #expect(store.data == original)
        #expect(repository.data == original)
    }

    @Test
    func failedCommitDoesNotPublishAndRepositoryRollsBackPartialChanges() throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        let movement = fixture.movement(category: category)
        try fixture.store.saveMovement(movement)
        let before = fixture.store.data

        // Fail after the category update has already been staged in SwiftData.
        var updated = category
        updated.name = "No debe persistir"
        #expect(throws: FinancePersistenceError.missingRecord) {
            try fixture.repository.apply(FinanceChanges(categories: [.update(updated)],
                                                        movements: [.delete(UUID())]))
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
            try repository.replaceSnapshot(original)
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


@MainActor
private final class InMemoryFinanceRepository: FinanceRepositoryProtocol {
    private(set) var data: FinanceData
    private(set) var batches: [FinanceChanges] = []
    var failWrites = false

    init(data: FinanceData) {
        self.data = data
    }

    func load(legacyURL: URL?) throws -> FinanceData { data }

    func apply(_ changes: FinanceChanges) throws {
        batches.append(changes)
        if failWrites { throw CocoaError(.fileWriteUnknown) }
        data = try changes.applying(to: data)
    }
}
