import Foundation
import Testing

@Suite("FinanceStore: archivo, restauración y eliminación")
@MainActor
struct FinanceStoreCategoryLifecycleTests {
    @Test
    func archivingPreservesHistoryAndCurrentMonthButEndsRecurrence() throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        let movement = fixture.movement(category: category, amount: 25)
        try fixture.store.saveMovement(movement)
        try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(),
                                    firstHalfAmount: 100, secondHalfAmount: 200)

        try fixture.store.archiveCategory(id: category.id, now: TestDates.storeDate(2024, 2, 15))

        #expect(fixture.store.category(category.id)?.isArchived == true)
        #expect(fixture.store.data.movements == [movement])
        #expect(fixture.store.limit(for: category.id, month: TestDates.storeDate()) == 300)
        #expect(fixture.store.limit(for: category.id, month: TestDates.storeDate(2024, 2)) == 300)
        #expect(fixture.store.limit(for: category.id, month: TestDates.storeDate(2024, 3)) == nil)
        #expect(fixture.store.selectableCategories().isEmpty)
        #expect(fixture.store.budgetCategories(in: TestDates.storeDate(), kind: .expense).map(\.id) == [category.id])
        #expect(fixture.store.budgetCategories(in: TestDates.storeDate(2024, 3), kind: .expense).isEmpty)
    }

    @Test
    func archivedCategoryAllowsEditingExistingMovementButRejectsNewAssignments() throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        var existing = fixture.movement(category: category)
        try fixture.store.saveMovement(existing)
        try fixture.store.archiveCategory(id: category.id, now: TestDates.storeDate())

        existing.amount = 20
        try fixture.store.saveMovement(existing)

        #expect(fixture.store.data.movements == [existing])
        #expect(throws: CategoryLifecycleError.self) {
            try fixture.store.saveMovement(fixture.movement(category: category))
        }
        #expect(throws: CategoryLifecycleError.self) {
            try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(),
                                        firstHalfAmount: 1, secondHalfAmount: 1)
        }
        #expect(throws: FinanceStoreError.self) {
            _ = try fixture.category("Hijo", parentID: category.id)
        }
    }

    @Test
    func restoringCategoryDoesNotReactivateClosedBudgets() throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(),
                                    firstHalfAmount: 100, secondHalfAmount: 200)
        try fixture.store.archiveCategory(id: category.id, now: TestDates.storeDate(2024, 2, 15))
        let endedRules = fixture.store.data.budgets

        try fixture.store.restoreCategory(id: category.id)

        #expect(fixture.store.category(category.id)?.isArchived == false)
        #expect(fixture.store.category(category.id)?.archiveBatchID == nil)
        #expect(fixture.store.data.budgets == endedRules)
        #expect(fixture.store.limit(for: category.id, month: TestDates.storeDate(2024, 3)) == nil)
        try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(2024, 4),
                                    firstHalfAmount: 1, secondHalfAmount: 2)
        #expect(fixture.store.limit(for: category.id, month: TestDates.storeDate(2024, 3)) == nil)
        #expect(fixture.store.limit(for: category.id, month: TestDates.storeDate(2024, 4)) == 3)
    }

    @Test
    func groupRestorationRespectsOriginalArchiveBatches() throws {
        let fixture = try FinanceTestFixture()
        let parent = try fixture.category("Grupo")
        let earlier = try fixture.category("Anterior", parentID: parent.id)
        let later = try fixture.category("Reciente", parentID: parent.id)
        try fixture.store.archiveCategory(id: earlier.id, now: TestDates.storeDate())
        let originalBatch = fixture.store.category(earlier.id)?.archiveBatchID
        try fixture.store.archiveCategory(id: parent.id, now: TestDates.storeDate(2024, 2))

        try fixture.store.restoreCategory(id: parent.id)

        #expect(fixture.store.category(parent.id)?.isArchived == false)
        #expect(fixture.store.category(later.id)?.isArchived == false)
        #expect(fixture.store.category(earlier.id)?.isArchived == true)
        #expect(fixture.store.category(earlier.id)?.archiveBatchID == originalBatch)
    }

    @Test
    func restoringChildAlsoRestoresParentButNotSiblings() throws {
        let fixture = try FinanceTestFixture()
        let parent = try fixture.category("Grupo")
        let child = try fixture.category("Hijo", parentID: parent.id)
        let sibling = try fixture.category("Hermano", parentID: parent.id)
        try fixture.store.archiveCategory(id: parent.id, now: TestDates.storeDate())

        try fixture.store.restoreCategory(id: child.id)

        #expect(fixture.store.category(parent.id)?.isArchived == false)
        #expect(fixture.store.category(child.id)?.isArchived == false)
        #expect(fixture.store.category(sibling.id)?.isArchived == true)
    }

    @Test(arguments: ["movement", "budget", "child", "archived child"])
    func dependentCategoryCannotBeDeleted(dependency: String) throws {
        let fixture = try FinanceTestFixture()
        let parent = try fixture.category()
        switch dependency {
        case "movement":
            try fixture.store.saveMovement(fixture.movement(category: parent))
        case "budget":
            try fixture.store.setBudget(categoryID: parent.id, month: TestDates.storeDate(),
                                        firstHalfAmount: 1, secondHalfAmount: 2)
        default:
            let child = try fixture.category("Hijo", parentID: parent.id)
            if dependency == "archived child" {
                try fixture.store.archiveCategory(id: child.id, now: TestDates.storeDate())
            }
        }
        let before = fixture.store.data
        #expect(throws: CategoryLifecycleError.hasDependencies) { try fixture.store.deleteCategory(id: parent.id) }
        #expect(fixture.store.data == before)
        #expect(try fixture.repository.load() == before)
    }

    @Test(arguments: [true, false])
    func emptyCategoryCanBeDeleted(archived: Bool) throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        if archived { try fixture.store.archiveCategory(id: category.id, now: TestDates.storeDate()) }
        try fixture.store.deleteCategory(id: category.id)
        #expect(fixture.store.category(category.id) == nil)
        #expect(try fixture.repository.load().categories.isEmpty)
    }
}
