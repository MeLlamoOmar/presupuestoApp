import Foundation
import Testing

@Suite("FinanceStore: movimientos y categorías")
@MainActor
struct FinanceStoreTests {
    @Test
    func createsEditsAndDeletesMovementWithoutDuplicatingIdentity() throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        var movement = fixture.movement(category: category, amount: decimal("12.34"), note: "  Compra \n")

        try fixture.store.saveMovement(movement)
        #expect(fixture.store.data.movements.count == 1)
        #expect(fixture.store.data.movements.first?.note == "Compra")
        movement.amount = decimal("20.01")
        movement.date = TestDates.storeDate(2024, 1, 16)
        movement.note = "Editado"
        try fixture.store.saveMovement(movement)

        #expect(fixture.store.data.movements == [movement])
        #expect(try fixture.repository.load().movements == [movement])
        try fixture.store.deleteMovement(id: movement.id)
        #expect(fixture.store.data.movements.isEmpty)
        #expect(try fixture.repository.load().movements.isEmpty)
    }

    @Test(arguments: ["0", "-1", "0.001", "1000000000000"])
    func invalidMovementAmountsLeaveStateUnchanged(input: String) throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        let before = fixture.store.data
        let movement = fixture.movement(category: category, amount: decimal(input))
        #expect(throws: FinanceStoreError.self) { try fixture.store.saveMovement(movement) }
        #expect(fixture.store.data == before)
        #expect(try fixture.repository.load() == before)
    }

    @Test
    func rejectsMissingOrWrongKindCategory() throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        var movement = fixture.movement(category: category)
        movement.kind = .income
        #expect(throws: FinanceStoreError.self) { try fixture.store.saveMovement(movement) }
        movement.categoryID = UUID()
        #expect(throws: FinanceStoreError.self) { try fixture.store.saveMovement(movement) }
        #expect(fixture.store.data.movements.isEmpty)
    }

    @Test
    func parentsCannotReceiveMovementsOrBudgetsButLeavesCan() throws {
        let fixture = try FinanceTestFixture()
        let parent = try fixture.category("Grupo")
        let child = try fixture.category("Hijo", parentID: parent.id)
        #expect(throws: FinanceStoreError.self) {
            try fixture.store.saveMovement(fixture.movement(category: parent))
        }
        #expect(throws: FinanceStoreError.self) {
            try fixture.store.setBudget(categoryID: parent.id, month: TestDates.storeDate(),
                                        firstHalfAmount: 1, secondHalfAmount: 1)
        }

        try fixture.store.saveMovement(fixture.movement(category: child))
        try fixture.store.setBudget(categoryID: child.id, month: TestDates.storeDate(),
                                    firstHalfAmount: 1, secondHalfAmount: 1)
        #expect(fixture.store.total(.expense, in: TestDates.storeDate(), categoryID: parent.id) == 10)
        #expect(fixture.store.limit(for: parent.id, month: TestDates.storeDate()) == 2)
        #expect(fixture.store.selectableCategories().map(\.id) == [child.id])
    }

    @Test
    func validatesCategoryHierarchyAndNames() throws {
        let fixture = try FinanceTestFixture()
        let parent = try fixture.category("  Café  ")
        let child = try fixture.category("Hijo", parentID: parent.id)
        #expect(parent.name == "Café")
        #expect(throws: FinanceStoreError.self) { _ = try fixture.category("cafe") }
        #expect(throws: FinanceStoreError.self) { _ = try fixture.category(" \n") }
        #expect(throws: FinanceStoreError.self) { _ = try fixture.category("Nieto", parentID: child.id) }
        #expect(throws: FinanceStoreError.self) { _ = try fixture.category("Ingreso", kind: .income, parentID: parent.id) }
        #expect(throws: FinanceStoreError.self) { _ = try fixture.category("Huérfano", parentID: UUID()) }
        _ = try fixture.category("Café", kind: .income) // Names are scoped by kind and parent.
        #expect(fixture.store.data.categories.count == 3)
    }

    @Test
    func creatingSubcategoryMovesExistingHistoryIntoGeneral() throws {
        let fixture = try FinanceTestFixture()
        let parent = try fixture.category("Grupo")
        let movement = fixture.movement(category: parent, amount: 50)
        try fixture.store.saveMovement(movement)
        try fixture.store.setBudget(categoryID: parent.id, month: TestDates.storeDate(),
                                    firstHalfAmount: 100, secondHalfAmount: 200)
        let budgetID = fixture.store.data.budgets.first?.id

        let before = fixture.store.data
        #expect(throws: FinanceStoreError.transferRequiresConsent) {
            _ = try fixture.category("Nuevo", parentID: parent.id)
        }
        #expect(try fixture.repository.load() == before)
        #expect(fixture.store.data == before)
        _ = try fixture.store.createCategory(name: "Nuevo", kind: .expense, parentID: parent.id,
                                             transferHistoryToGeneral: true)
        let general = try #require(fixture.store.children(of: parent.id).first { $0.name == "General" })

        #expect(fixture.store.data.movements.first?.id == movement.id)
        #expect(fixture.store.data.movements.first?.categoryID == general.id)
        #expect(fixture.store.data.budgets.first?.id == budgetID)
        #expect(fixture.store.data.budgets.first?.categoryID == general.id)
        #expect(fixture.store.total(.expense, in: TestDates.storeDate(), categoryID: parent.id) == 50)
        #expect(fixture.store.limit(for: parent.id, month: TestDates.storeDate()) == 300)
    }

    @Test
    func totalsFilterKindMonthHalfAndCategoryGroup() throws {
        let fixture = try FinanceTestFixture()
        let parent = try fixture.category("Grupo")
        let child = try fixture.category("Hijo", parentID: parent.id)
        let other = try fixture.category("Otro")
        let income = try fixture.category("Salario", kind: .income)
        for (category, amount, month, day) in [(child, 10, 1, 15), (child, 20, 1, 16),
                                              (other, 30, 1, 20), (income, 100, 1, 1), (child, 999, 2, 1)] {
            try fixture.store.saveMovement(fixture.movement(category: category, amount: Decimal(amount),
                                                            date: TestDates.storeDate(2024, month, day)))
        }

        let expense = fixture.store.total(.expense, in: TestDates.storeDate())
        let received = fixture.store.total(.income, in: TestDates.storeDate())

        #expect(expense == 60)
        #expect(received == 100)
        #expect(fixture.store.total(.expense, in: TestDates.storeDate(), categoryID: parent.id) == 30)
        #expect(fixture.store.total(.expense, in: TestDates.storeDate(), period: .firstHalf) == 10)
        #expect(fixture.store.total(.expense, in: TestDates.storeDate(), period: .secondHalf) == 50)
    }

    @Test
    func movementSortIsStableForEqualDates() throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        let low = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let high = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        for id in [high, low] {
            let movement = Movement(id: id, kind: .expense, amount: 10, date: TestDates.storeDate(),
                                    categoryID: category.id, note: "")
            try fixture.store.saveMovement(movement)
        }
        let ordered = fixture.store.movements(in: TestDates.storeDate()).map(\.id)
        #expect(ordered == [low, high])
    }

    @Test
    func missingMovementDeletionIsIdempotent() throws {
        let fixture = try FinanceTestFixture()
        let before = fixture.store.data
        try fixture.store.deleteMovement(id: UUID())
        #expect(fixture.store.data == before)
    }
}
