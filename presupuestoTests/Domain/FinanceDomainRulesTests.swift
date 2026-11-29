import Foundation
import Testing

@Suite("Reglas de dominio sin persistencia")
nonisolated struct FinanceDomainRulesTests {
    @Test
    func archivedMovementAllowsOnlyExistingAssignmentAndNormalizesNote() throws {
        let category = FinanceCategory(name: "Archivo", kind: .expense, symbol: "tag",
                                       archivedAt: TestDates.date())
        let existing = Movement(kind: .expense, amount: 25, date: TestDates.date(),
                                categoryID: category.id, note: "")
        var edited = existing
        edited.note = "  Recibo\n"
        let data = FinanceData(categories: [category], movements: [existing])

        #expect(try edited.validated(in: data, replacing: existing).note == "Recibo")
        #expect(throws: CategoryLifecycleError.archivedCategory) {
            try edited.validated(in: data, replacing: nil)
        }
        edited.amount = 0
        #expect(throws: FinanceDomainError.invalidAmount) {
            try edited.validated(in: data, replacing: existing)
        }
    }

    @Test
    func categoryArchiveUsesGivenCalendarAndKeepsEarlierBudgetEnd() throws {
        let calendar = TestDates.calendar(timeZone: "America/Santo_Domingo")
        let now = TestDates.date(2024, 12, 31, hour: 22, calendar: calendar)
        let start = TestDates.date(2024, 12, calendar: calendar)
        let end = TestDates.date(2025, 1, calendar: calendar)
        let root = FinanceCategory(name: "Grupo", kind: .expense, symbol: "tag")
        let child = FinanceCategory(name: "Hijo", kind: .expense, symbol: "tag", parentID: root.id)
        let rule = BudgetRule(categoryID: child.id, month: start, limit: 40)
        let closed = BudgetRule(categoryID: child.id, month: TestDates.date(2024, 11, calendar: calendar),
                                limit: 30, endsBefore: start)
        let data = FinanceData(categories: [root, child], budgets: [closed, rule])
        let batch = UUID()

        let archived = try CategoryRules(data: data).archive(id: root.id, now: now, batch: batch, calendar: calendar)
            .applying(to: data)
        #expect(archived.categories.map(\.archiveBatchID) == [batch, batch])
        #expect(archived.budgets[0] == closed)
        #expect(archived.budgets[1].endsBefore == end)
        let restored = try CategoryRules(data: archived).restore(id: root.id).applying(to: archived)
        #expect(restored.categories == data.categories)
        #expect(restored.budgets == archived.budgets)
    }

    @Test
    func usdReplacementRoundsHalvesAndPreservesPreviousRule() throws {
        let january = TestDates.storeDate()
        let february = TestDates.storeDate(2024, 2)
        let category = FinanceCategory(name: "USD", kind: .expense, symbol: "tag", preferredCurrencyCode: "USD")
        let older = BudgetRule(categoryID: category.id, month: january, limit: 120, exchangeRate: 60)
        let replaced = BudgetRule(categoryID: category.id, month: february, limit: 100)
        let data = FinanceData(categories: [category], budgets: [older, replaced], usdToDOPRate: 65)
        let id = UUID()

        let next = try BudgetRules(data: data).replace(id: id, continuationID: UUID(), categoryID: category.id, month: february,
                                                      firstHalfAmount: decimal("0.01"), secondHalfAmount: decimal("0.01"),
                                                      exchangeRate: decimal("0.5")).applying(to: data)
        #expect(next.budgets.first == older)
        #expect(next.budgets.last?.id == id)
        #expect(next.budgets.last?.limit == decimal("0.02"))
        #expect(next.budgets.last?.exchangeRate == decimal("0.5"))
        #expect(next.usdToDOPRate == 65)
    }

    @Test
    func budgetResolversAgreeOnTiesAndExclusiveExpiration() {
        let categoryID = UUID()
        let january = TestDates.storeDate()
        let february = TestDates.storeDate(2024, 2)
        let march = TestDates.storeDate(2024, 3)
        let older = BudgetRule(categoryID: categoryID, month: january, limit: 100)
        let closed = BudgetRule(categoryID: categoryID, month: february, limit: 200, endsBefore: march)
        let sameMonth = BudgetRule(categoryID: categoryID, month: february, limit: 300)
        let data = FinanceData(budgets: [older, closed, sameMonth])
        let rules = BudgetRules(data: data)

        #expect(rules.effective(for: categoryID, month: february) == closed)
        #expect(rules.effectiveByCategory(in: february)[categoryID] == closed)
        #expect(rules.effective(for: categoryID, month: march) == nil)
        #expect(rules.effectiveByCategory(in: march)[categoryID] == nil)
        #expect(PeriodSummary(data: data, month: march, period: .month).rules[categoryID] == nil)
    }
}
