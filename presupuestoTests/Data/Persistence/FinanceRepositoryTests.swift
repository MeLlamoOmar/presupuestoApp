import Foundation
import SwiftData
import Testing

@Suite("FinanceRepository: guardado, recuperación e integridad")
@MainActor
struct FinanceRepositoryTests {
    @Test
    func targetedWritesKeepPositionsOfSurvivingRecords() throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        let first = fixture.movement(category: category)
        var second = fixture.movement(category: category)
        let third = fixture.movement(category: category)
        try fixture.store.saveMovement(first)
        try fixture.store.saveMovement(second)
        try fixture.store.deleteMovement(id: first.id)
        second.amount = 50
        try fixture.store.saveMovement(second)
        try fixture.store.saveMovement(third)
        try fixture.store.setExchangeRate(60)
        try fixture.store.setExchangeRate(62)

        let context = ModelContext(fixture.container)
        let stored = try context.fetch(FetchDescriptor<StoredMovement>(sortBy: [SortDescriptor(\.position)]))
        #expect(stored.map(\.position) == [1, 2])
        #expect(stored.map(\.value) == [second, third])
        #expect(try FinanceRepository(container: fixture.container).load() == fixture.store.data)
        #expect(try context.fetchCount(FetchDescriptor<StoredExchangeRate>()) == 1)
    }

    @Test
    func inconsistentExistingStoreBlocksWritesAndRetainsOriginalRecords() throws {
        let fixture = try FinanceTestFixture()
        let missingCategory = UUID()
        let movement = Movement(kind: .expense, amount: 15, date: TestDates.storeDate(),
                                categoryID: missingCategory, note: "Histórico")
        let context = ModelContext(fixture.container)
        context.insert(StoredMovement(value: movement, position: 0))
        try context.save()

        let reopened = FinanceStore(repository: FinanceRepository(container: fixture.container))
        #expect(reopened.loadError != nil)
        #expect(throws: (any Error).self) { try reopened.setExchangeRate(60) }
        let verification = ModelContext(fixture.container)
        #expect(try verification.fetch(FetchDescriptor<StoredMovement>()).map(\.value) == [movement])
        #expect(try verification.fetchCount(FetchDescriptor<StoredExchangeRate>()) == 0)
    }

    @Test(arguments: ["missing parent", "self", "cycle", "grandchild", "wrong kind", "archived parent",
                      "missing budget category", "wrong movement kind"])
    func rejectsBrokenRelationships(problem: String) throws {
        let fixture = try FinanceTestFixture()
        let parent = try fixture.category()
        let child = try fixture.category("Hijo", parentID: parent.id)
        let before = fixture.store.data
        var invalid = before
        switch problem {
        case "missing parent": invalid.categories[1].parentID = UUID()
        case "self": invalid.categories[0].parentID = parent.id
        case "cycle": invalid.categories[0].parentID = child.id
        case "grandchild": invalid.categories.append(.init(name: "Nieto", kind: .expense, symbol: "tag", parentID: child.id))
        case "wrong kind": invalid.categories[1].kind = .income
        case "archived parent": invalid.categories[0].archivedAt = TestDates.storeDate()
        case "missing budget category": invalid.budgets.append(.init(categoryID: UUID(), month: TestDates.storeDate(), limit: 5))
        default: invalid.movements.append(.init(kind: .income, amount: 5, date: TestDates.storeDate(), categoryID: child.id, note: ""))
        }
        #expect(throws: FinancePersistenceError.self) { try fixture.repository.replaceSnapshot(invalid) }
        #expect(try fixture.repository.load() == before)
    }

    @Test
    func roundTripRetainsEveryFinancialFieldAndArrayOrder() throws {
        let fixture = try FinanceTestFixture()
        let parent = try fixture.category("Grupo", currency: .usd)
        let child = try fixture.category("Hijo", parentID: parent.id, currency: .usd)
        try fixture.store.updateCategory(id: child.id, name: "Hijo editado", preferredCurrency: .usd,
                                         appearance: CategoryAppearance(symbol: "star", color: .purple),
                                         inheritsAppearance: false)
        try fixture.store.setExchangeRate(decimal("60.1234"))
        try fixture.store.saveMovement(fixture.movement(category: child, amount: decimal("123.45"), note: "Nota"))
        try fixture.store.setBudget(categoryID: child.id, month: TestDates.storeDate(),
                                    firstHalfAmount: decimal("1.23"), secondHalfAmount: decimal("4.56"))
        try fixture.store.archiveCategory(id: parent.id, now: TestDates.storeDate(2024, 2, 15))
        let expected = fixture.store.data

        let loaded = try FinanceRepository(container: fixture.container).load()

        #expect(loaded == expected)
        #expect(loaded.budgets.first?.exchangeRate == decimal("60.1234"))
        #expect(loaded.categories.last?.inheritsAppearance == false)
        #expect(loaded.categories.last?.archiveBatchID != nil)
    }

    @Test
    func synchronizeUpdatesDeletesReordersAndClearsExchangeRate() throws {
        let fixture = try FinanceTestFixture()
        let first = try fixture.category("Primera")
        let second = try fixture.category("Segunda")
        let removed = try fixture.category("Eliminar")
        for category in [first, second, removed] {
            try fixture.store.saveMovement(fixture.movement(category: category))
            try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(),
                                        firstHalfAmount: 1, secondHalfAmount: 2)
        }
        try fixture.store.setExchangeRate(60)
        var next = fixture.store.data
        next.categories = [second, first]
        next.categories[0].name = "Actualizada"
        next.movements.removeAll { $0.categoryID == removed.id }
        next.movements.reverse()
        next.movements[0].amount = decimal("99.99")
        next.budgets.removeAll { $0.categoryID == removed.id }
        next.budgets.reverse()
        next.budgets[0].endsBefore = TestDates.storeDate(2024, 3)
        next.usdToDOPRate = nil

        try fixture.repository.replaceSnapshot(next)
        try fixture.repository.replaceSnapshot(next) // Repeated saves must not duplicate records.
        let loaded = try FinanceRepository(container: fixture.container).load()

        #expect(loaded == next)
        let context = ModelContext(fixture.container)
        #expect(try context.fetchCount(FetchDescriptor<StoredCategory>()) == 2)
        #expect(try context.fetchCount(FetchDescriptor<StoredMovement>()) == 2)
        #expect(try context.fetchCount(FetchDescriptor<StoredBudgetRule>()) == 2)
        #expect(try context.fetchCount(FetchDescriptor<StoredExchangeRate>()) == 0)
    }

    @Test(arguments: ["categories", "movements", "budgets"])
    func rejectsDuplicateIdentifiersAndRollsBack(entity: String) throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        try fixture.store.saveMovement(fixture.movement(category: category))
        try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(),
                                    firstHalfAmount: 1, secondHalfAmount: 2)
        let before = fixture.store.data
        var invalid = before
        invalid.categories[0].name = "Cambio previo al error"
        switch entity {
        case "categories": invalid.categories.append(invalid.categories[0])
        case "movements": invalid.movements.append(invalid.movements[0])
        default: invalid.budgets.append(invalid.budgets[0])
        }

        #expect(throws: FinancePersistenceError.self) { try fixture.repository.replaceSnapshot(invalid) }

        #expect(try fixture.repository.load() == before)
        #expect(try FinanceRepository(container: fixture.container).load() == before)
    }

    @Test
    func initializationIsIdempotentAndEmptyDataIsNotReseeded() throws {
        let container = try FinancePersistence.makeContainer(inMemory: true)
        let repository = FinanceRepository(container: container)
        let first = try repository.load()
        let second = try FinanceRepository(container: container).load()
        #expect(!first.categories.isEmpty)
        #expect(first == second)
        try repository.replaceSnapshot(FinanceData())

        let empty = try FinanceRepository(container: container).load()

        #expect(empty == FinanceData())
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<FinanceInitialization>()) == 1)
    }

    @Test
    func independentMemoryContainersNeverShareData() throws {
        let first = try FinanceTestFixture()
        let second = try FinanceTestFixture()
        _ = try first.category("Solo primera")
        let loadedSecond = try second.repository.load()
        #expect(loadedSecond == FinanceData())
        #expect(first.store.data.categories.count == 1)
    }

    @Test
    func isolatedDiskStoreSurvivesContainerReopening() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("test.store")
        let category = FinanceCategory(name: "Disco", kind: .expense, symbol: "tag")
        let expected = FinanceData(categories: [category],
                                   movements: [Movement(kind: .expense, amount: decimal("12.34"),
                                                        date: TestDates.storeDate(), categoryID: category.id, note: "Local")],
                                   usdToDOPRate: decimal("60.1234"))
        do {
            let container = try FinancePersistence.makeContainer(url: url)
            let repository = FinanceRepository(container: container)
            _ = try repository.load()
            try repository.replaceSnapshot(expected)
        }

        let reopened = try FinancePersistence.makeContainer(url: url)
        let loaded = try FinanceRepository(container: reopened).load()

        #expect(loaded == expected)
    }
}

@MainActor
func temporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("presupuesto-tests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}
