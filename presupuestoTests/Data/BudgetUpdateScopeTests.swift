import Foundation
import Testing

@Suite("Alcances de cambios presupuestarios")
@MainActor
struct BudgetUpdateScopeTests {
    @Test(arguments: BudgetUpdateScope.allCases)
    func scopesAcrossYearBoundary(scope: BudgetUpdateScope) throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        let november = TestDates.storeDate(2024, 11)
        let december = TestDates.storeDate(2024, 12)
        let january = TestDates.storeDate(2025, 1)
        let february = TestDates.storeDate(2025, 2)
        let march = TestDates.storeDate(2025, 3)
        try fixture.store.setBudget(categoryID: category.id, month: november, firstHalfAmount: 2500, secondHalfAmount: 0)
        try fixture.store.setBudget(categoryID: category.id, month: march, firstHalfAmount: 4000, secondHalfAmount: 0)
        let future = fixture.store.budget(for: category.id, month: march)
        let before = fixture.store.data

        if scope == .replaceFutureRules {
            #expect(throws: FinanceStoreError.budgetReplacementRequiresConfirmation) {
                try fixture.store.setBudget(categoryID: category.id, month: december,
                                            firstHalfAmount: 3000, secondHalfAmount: 0, scope: scope)
            }
            #expect(fixture.store.data == before)
            #expect(try fixture.repository.load() == before)
        }
        try fixture.store.setBudget(categoryID: category.id, month: december,
                                    firstHalfAmount: 3000, secondHalfAmount: 0, scope: scope,
                                    confirmedReplacement: scope == .replaceFutureRules)

        let reloaded = FinanceStore(repository: FinanceRepository(container: fixture.container))
        let values = [november, december, january, february, march].map {
            reloaded.limit(for: category.id, month: $0)
        }
        switch scope {
        case .currentMonthOnly: #expect(values == [2500, 3000, 2500, 2500, 4000])
        case .untilNextRule: #expect(values == [2500, 3000, 3000, 3000, 4000])
        case .replaceFutureRules: #expect(values == [2500, 3000, 3000, 3000, 3000])
        }
        if scope != .replaceFutureRules {
            #expect(reloaded.budget(for: category.id, month: march) == future)
        }
    }

    @Test(arguments: BudgetUpdateScope.allCases)
    func immediateNextRuleIsNotDuplicated(scope: BudgetUpdateScope) throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        let start = TestDates.storeDate(2024, 12)
        let next = TestDates.storeDate(2025, 1)
        try fixture.store.setBudget(categoryID: category.id, month: start, firstHalfAmount: 2500, secondHalfAmount: 0)
        try fixture.store.setBudget(categoryID: category.id, month: next, firstHalfAmount: 4000, secondHalfAmount: 0)
        try fixture.store.setBudget(categoryID: category.id, month: start,
                                    firstHalfAmount: 3000, secondHalfAmount: 0, scope: scope,
                                    confirmedReplacement: scope == .replaceFutureRules)

        #expect(fixture.store.data.budgets.count == (scope == .replaceFutureRules ? 1 : 2))
        #expect(fixture.store.limit(for: category.id, month: next) == (scope == .replaceFutureRules ? 3000 : 4000))
        #expect(fixture.store.limit(for: category.id, month: start) == 3000)
    }

    @Test
    func oneMonthZeroResumesHistoricalRateAndRespectsExpiration() throws {
        let category = FinanceCategory(name: "USD", kind: .expense, symbol: "tag")
        let january = TestDates.storeDate()
        let february = TestDates.storeDate(2024, 2)
        let march = TestDates.storeDate(2024, 3)
        let april = TestDates.storeDate(2024, 4)
        let original = BudgetRule(categoryID: category.id, month: january, limit: 1800,
                                  firstHalfAmount: 10, secondHalfAmount: 20, currencyCode: "USD",
                                  exchangeRate: 60, endsBefore: april)
        let fixture = try FinanceTestFixture(data: FinanceData(categories: [category], budgets: [original],
                                                               usdToDOPRate: 70))
        // Edit the same month twice. The existing March continuation must be reused.
        for _ in 0..<2 {
            try fixture.store.setBudget(categoryID: category.id, month: february,
                                        firstHalfAmount: 0, secondHalfAmount: 0, scope: .currentMonthOnly)
        }
        #expect(fixture.store.budget(for: category.id, month: january) == original)
        #expect(fixture.store.limit(for: category.id, month: february, period: .secondHalf) == 0)
        let resumed = try #require(fixture.store.budget(for: category.id, month: march))
        #expect(resumed.exchangeRate == 60)
        #expect(resumed.currency == .usd)
        #expect(resumed.amount(for: .secondHalf) == 1200)
        #expect(resumed.endsBefore == april)
        #expect(fixture.store.budget(for: category.id, month: april) == nil)
        #expect(fixture.store.data.budgets.count == 3)
    }

    @Test
    func oneMonthRuleDoesNotFillUnplannedMonths() throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        let january = TestDates.storeDate()
        let february = TestDates.storeDate(2024, 2)
        let march = TestDates.storeDate(2024, 3)
        try fixture.store.setBudget(categoryID: category.id, month: march, firstHalfAmount: 10, secondHalfAmount: 0)
        try fixture.store.setBudget(categoryID: category.id, month: january, firstHalfAmount: 0, secondHalfAmount: 0,
                                    scope: .currentMonthOnly)
        #expect(fixture.store.limit(for: category.id, month: january) == 0)
        #expect(fixture.store.limit(for: category.id, month: february) == nil)
        #expect(fixture.store.limit(for: category.id, month: march) == 10)
    }

    @Test
    func replacingSavedRuleInSelectedMonthRequiresConfirmation() throws {
        let fixture = try FinanceTestFixture()
        let category = try fixture.category()
        let month = TestDates.storeDate()
        try fixture.store.setBudget(categoryID: category.id, month: month, firstHalfAmount: 10, secondHalfAmount: 0)
        #expect(throws: FinanceStoreError.budgetReplacementRequiresConfirmation) {
            try fixture.store.setBudget(categoryID: category.id, month: month, firstHalfAmount: 20, secondHalfAmount: 0,
                                        scope: .replaceFutureRules)
        }
        #expect(fixture.store.limit(for: category.id, month: month) == 10)
    }
}
