import Foundation
import Testing

@Suite("FinanceStore: reglas recurrentes y planificación")
@MainActor
struct FinanceStoreBudgetTests {
    @Test
    func recurringBudgetStartsInSelectedMonthAndCrossesYearBoundary() throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        let december = TestDates.storeDate(2024, 12)
        try fixture.store.setBudget(categoryID: category.id, month: december,
                                    firstHalfAmount: 100, secondHalfAmount: 200)

        let before = fixture.store.budget(for: category.id, month: TestDates.storeDate(2024, 11))
        let current = fixture.store.budget(for: category.id, month: december)
        let future = fixture.store.budget(for: category.id, month: TestDates.storeDate(2025, 1))

        #expect(before == nil)
        #expect(current?.limit == 300)
        #expect(future == current)
        #expect(fixture.store.data.movements.isEmpty)
    }

    @Test
    func changedBudgetSelectsLatestRuleAndPreservesEarlierMonths() throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        let january = TestDates.storeDate()
        try fixture.store.setBudget(categoryID: category.id, month: january,
                                    firstHalfAmount: 100, secondHalfAmount: 200)
        let original = fixture.store.budget(for: category.id, month: january)

        try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(2024, 3, 20),
                                    firstHalfAmount: 400, secondHalfAmount: 500)

        #expect(fixture.store.budget(for: category.id, month: january) == original)
        #expect(fixture.store.limit(for: category.id, month: TestDates.storeDate(2024, 2)) == 300)
        #expect(fixture.store.limit(for: category.id, month: TestDates.storeDate(2024, 3)) == 900)
        #expect(fixture.store.limit(for: category.id, month: TestDates.storeDate(2024, 4)) == 900)
        #expect(fixture.store.data.budgets.count == 2)
        #expect(fixture.store.data.budgets.last?.month == MonthCalendar.startOfMonth(TestDates.storeDate(2024, 3)))
    }

    @Test
    func editingEarlierMonthReplacesLaterRulesOnlyForThatCategory() throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        let other = try fixture.category("Transporte")
        for month in [1, 3, 5] {
            try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(2024, month),
                                        firstHalfAmount: Decimal(month), secondHalfAmount: 0)
        }
        try fixture.store.setBudget(categoryID: other.id, month: TestDates.storeDate(2024, 5),
                                    firstHalfAmount: 99, secondHalfAmount: 0)

        try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(2024, 3),
                                    firstHalfAmount: 20, secondHalfAmount: 30,
                                    scope: .replaceFutureRules, confirmedReplacement: true)

        #expect(fixture.store.limit(for: category.id, month: TestDates.storeDate()) == 1)
        #expect(fixture.store.limit(for: category.id, month: TestDates.storeDate(2024, 5)) == 50)
        #expect(fixture.store.limit(for: other.id, month: TestDates.storeDate(2024, 5)) == 99)
        #expect(fixture.store.data.budgets.filter { $0.categoryID == category.id }.count == 2)
    }

    @Test
    func changingSettingsRatePreservesHistoricalBudgetRatesAcrossReload() throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category(currency: .usd)
        try fixture.store.setExchangeRate(60)
        try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(),
                                    firstHalfAmount: 10, secondHalfAmount: 20)
        let original = fixture.store.budget(for: category.id, month: TestDates.storeDate())

        try fixture.store.setExchangeRate(65)
        try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(2024, 3),
                                    firstHalfAmount: 10, secondHalfAmount: 20)
        let reloaded = FinanceStore(repository: FinanceRepository(container: fixture.container))

        #expect(reloaded.loadError == nil)
        #expect(reloaded.data.usdToDOPRate == 65)
        #expect(reloaded.budget(for: category.id, month: TestDates.storeDate()) == original)
        #expect(reloaded.budget(for: category.id, month: TestDates.storeDate(2024, 2))?.exchangeRate == 60)
        #expect(reloaded.limit(for: category.id, month: TestDates.storeDate(2024, 2)) == 1800)
        #expect(reloaded.budget(for: category.id, month: TestDates.storeDate(2024, 3))?.exchangeRate == 65)
        #expect(reloaded.limit(for: category.id, month: TestDates.storeDate(2024, 3)) == 1950)
    }

    @Test
    func changingBudgetCurrencyPreservesEarlierCurrencyAndAmounts() throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(),
                                    firstHalfAmount: 100, secondHalfAmount: 200)
        let original = fixture.store.budget(for: category.id, month: TestDates.storeDate())

        try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(2024, 2),
                                    firstHalfAmount: 10, secondHalfAmount: 20,
                                    currency: .usd, exchangeRate: 60)

        #expect(fixture.store.budget(for: category.id, month: TestDates.storeDate()) == original)
        #expect(original?.currency == .dop)
        #expect(original?.exchangeRate == nil)
        let changed = fixture.store.budget(for: category.id, month: TestDates.storeDate(2024, 2))
        #expect(changed?.currency == .usd)
        #expect(changed?.limit == 1800)
        #expect(changed?.sourceAmount(for: .month) == 30)
    }

    @Test
    func unknownCategoryCannotReceiveBudget() throws {
        let fixture = try FinanceTestFixture()
        let before = fixture.store.data
        #expect(throws: FinanceStoreError.self) {
            try fixture.store.setBudget(categoryID: UUID(), month: TestDates.storeDate(),
                                        firstHalfAmount: 1, secondHalfAmount: 2)
        }
        #expect(fixture.store.data == before)
    }

    @Test
    func explicitRateOverridesSettingsAndDOPIgnoresRate() throws {
        let fixture = try FinanceTestFixture()
        let usd = try fixture.category("USD", currency: .usd)
        let dop = try fixture.category("DOP")
        try fixture.store.setExchangeRate(65)

        try fixture.store.setBudget(categoryID: usd.id, month: TestDates.storeDate(),
                                    firstHalfAmount: 10, secondHalfAmount: 0, exchangeRate: 60)
        try fixture.store.setBudget(categoryID: dop.id, month: TestDates.storeDate(),
                                    firstHalfAmount: 10, secondHalfAmount: 0, exchangeRate: 60)

        #expect(fixture.store.budget(for: usd.id, month: TestDates.storeDate())?.exchangeRate == 60)
        #expect(fixture.store.limit(for: usd.id, month: TestDates.storeDate()) == 600)
        #expect(fixture.store.budget(for: dop.id, month: TestDates.storeDate())?.exchangeRate == nil)
        #expect(fixture.store.limit(for: dop.id, month: TestDates.storeDate()) == 10)
    }

    @Test
    func roundsEachQuincenaBeforeSummingMonthlyDOP() throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category(currency: .usd)
        try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(),
                                    firstHalfAmount: decimal("0.01"), secondHalfAmount: decimal("0.01"),
                                    exchangeRate: decimal("0.5"))
        let monthly = fixture.store.limit(for: category.id, month: TestDates.storeDate())
        #expect(monthly == decimal("0.02"))
        #expect(monthly != Money.convertToDOP(decimal("0.02"), rate: decimal("0.5")))
    }

    @Test(arguments: ["0", "-1", "1.23456", "1000001"])
    func invalidRatesCannotChangeSettingsOrBudgets(input: String) throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category(currency: .usd)
        try fixture.store.setExchangeRate(60)
        let before = fixture.store.data
        let rate = decimal(input)

        #expect(throws: FinanceStoreError.self) { try fixture.store.setExchangeRate(rate) }
        #expect(throws: FinanceStoreError.self) {
            try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(),
                                        firstHalfAmount: 1, secondHalfAmount: 1, exchangeRate: rate)
        }
        #expect(fixture.store.data == before)
    }

    @Test
    func usdBudgetRequiresRateAndZeroBudgetIsValid() throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category(currency: .usd)
        #expect(throws: FinanceStoreError.self) {
            try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(),
                                        firstHalfAmount: 1, secondHalfAmount: 1)
        }
        #expect(fixture.store.data.budgets.isEmpty)

        try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(),
                                    firstHalfAmount: 0, secondHalfAmount: 0, currency: .dop)
        #expect(fixture.store.limit(for: category.id, month: TestDates.storeDate()) == 0)
    }

    @Test(arguments: ["-1", "0.001", "1000000000000"])
    func rejectsInvalidAmountsInEitherHalf(input: String) throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        let before = fixture.store.data
        let amount = decimal(input)
        #expect(throws: FinanceStoreError.self) {
            try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(),
                                        firstHalfAmount: amount, secondHalfAmount: 0)
        }
        #expect(throws: FinanceStoreError.self) {
            try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(),
                                        firstHalfAmount: 0, secondHalfAmount: amount)
        }
        #expect(fixture.store.data == before)
    }

    @Test
    func expiredLatestRuleDoesNotReviveOlderBudget() throws {
        let category = FinanceCategory(name: "Comida", kind: .expense, symbol: "fork.knife")
        let older = BudgetRule(categoryID: category.id, month: TestDates.storeDate(), limit: 100)
        let latest = BudgetRule(categoryID: category.id, month: TestDates.storeDate(2024, 3),
                                limit: 200, endsBefore: TestDates.storeDate(2024, 5))
        let fixture = try FinanceTestFixture(data: FinanceData(categories: [category], budgets: [latest, older]))

        let april = fixture.store.budget(for: category.id, month: TestDates.storeDate(2024, 4))
        let may = fixture.store.budget(for: category.id, month: TestDates.storeDate(2024, 5))

        #expect(april?.id == latest.id)
        #expect(may == nil)
    }

    @Test
    func availableBudgetIsPlannedExpenseMinusActualExpense() throws {
        let fixture = try FinanceTestFixture()
        let expense = try fixture.category()
        let income = try fixture.category("Salario", kind: .income)
        for (category, first, second) in [(expense, 100, 200), (income, 500, 500)] {
            try fixture.store.setBudget(categoryID: category.id, month: TestDates.storeDate(),
                                        firstHalfAmount: Decimal(first), secondHalfAmount: Decimal(second))
        }
        try fixture.store.saveMovement(fixture.movement(category: expense, amount: 40,
                                                        date: TestDates.storeDate(2024, 1, 15)))
        try fixture.store.saveMovement(fixture.movement(category: expense, amount: 250,
                                                        date: TestDates.storeDate(2024, 1, 16)))
        try fixture.store.saveMovement(fixture.movement(category: income, amount: 500))

        let month = fixture.store.budgetSummary(in: TestDates.storeDate(), period: .month)
        let first = fixture.store.budgetSummary(in: TestDates.storeDate(), period: .firstHalf)
        let second = fixture.store.budgetSummary(in: TestDates.storeDate(), period: .secondHalf)

        // There is no available-budget API: compare existing planned and actual fields.
        #expect(month.assignedExpense - month.actualExpense == 10)
        #expect(first.assignedExpense - first.actualExpense == 60)
        #expect(second.assignedExpense - second.actualExpense == -50)
        #expect(month.plannedBalance == 700)
        #expect(month.actualBalance == 210)
        #expect(!month.isPartial)
        #expect(first.assignedExpense == 100) // No transfer of unused money between halves.
    }

    @Test
    func summaryDistinguishesUnplannedAndLegacyUndistributedCategories() throws {
        let category = FinanceCategory(name: "Legado", kind: .expense, symbol: "tag")
        let legacy = BudgetRule(categoryID: category.id, month: TestDates.storeDate(), limit: 300)
        let fixture = try FinanceTestFixture(data: FinanceData(categories: [category], budgets: [legacy]))
        _ = try fixture.category("Sin plan")

        let summary = fixture.store.budgetSummary(in: TestDates.storeDate(), period: .firstHalf)
        let month = fixture.store.budgetSummary(in: TestDates.storeDate(), period: .month)

        #expect(summary.unplannedCount == 1)
        #expect(summary.pendingDistributionCount == 1)
        #expect(summary.assignedExpense == 0)
        #expect(summary.isPartial)
        #expect(month.assignedExpense == 300)
    }
}
