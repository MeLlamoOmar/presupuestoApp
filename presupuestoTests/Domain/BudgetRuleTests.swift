import Foundation
import Testing

@Suite("BudgetRule: importes y moneda histórica")
nonisolated struct BudgetRuleTests {
    @Test(arguments: [(BudgetPeriod.month, 300), (.firstHalf, 100), (.secondHalf, 200)])
    func distributedDOPAmounts(period: BudgetPeriod, expected: Int) {
        let rule = BudgetRule(categoryID: UUID(), month: TestDates.date(), limit: 300,
                              firstHalfAmount: 100, secondHalfAmount: 200, currencyCode: "DOP")
        let source = rule.sourceAmount(for: period)
        let amount = rule.amount(for: period)
        #expect(rule.isDistributed)
        #expect(source == Decimal(expected))
        #expect(amount == Decimal(expected))
    }

    @Test(arguments: [(BudgetPeriod.month, "18.03", "0.3"),
                      (.firstHalf, "6.01", "0.1"), (.secondHalf, "12.02", "0.2")])
    func usdRetainsOriginalAmountsAndSavedRate(period: BudgetPeriod, expected: String, source: String) {
        let rule = BudgetRule(categoryID: UUID(), month: TestDates.date(), limit: decimal("18.03"),
                              firstHalfAmount: decimal("0.1"), secondHalfAmount: decimal("0.2"),
                              currencyCode: "USD", exchangeRate: decimal("60.1"))
        let amount = rule.amount(for: period)
        #expect(amount == decimal(expected))
        #expect(rule.sourceAmount(for: period) == decimal(source))
        #expect(rule.exchangeRate == decimal("60.1"))
    }

    @Test(arguments: [nil, Decimal.zero, Decimal(-1)] as [Decimal?])
    func invalidSavedUSDRateLeavesHalfAmountsUnavailable(rate: Decimal?) {
        let rule = BudgetRule(categoryID: UUID(), month: TestDates.date(), limit: 600,
                              firstHalfAmount: 5, secondHalfAmount: 5,
                              currencyCode: "USD", exchangeRate: rate)
        #expect(rule.amount(for: .firstHalf) == nil)
        #expect(rule.amount(for: .secondHalf) == nil)
        #expect(rule.amount(for: .month) == 600)
    }

    @Test
    func legacyMonthlyBudgetDoesNotInventHalfAmounts() {
        let rule = BudgetRule(categoryID: UUID(), month: TestDates.date(), limit: 300)
        #expect(!rule.isDistributed)
        #expect(rule.currency == .dop)
        #expect(rule.sourceAmount(for: .month) == 300)
        #expect(rule.amount(for: .firstHalf) == nil)
        #expect(rule.amount(for: .secondHalf) == nil)
    }

    @Test
    func incompleteDistributionIsNotTreatedAsComplete() {
        let rule = BudgetRule(categoryID: UUID(), month: TestDates.date(), limit: 300,
                              firstHalfAmount: 100)
        #expect(!rule.isDistributed)
        #expect(rule.sourceAmount(for: .month) == 300)
        #expect(rule.sourceAmount(for: .firstHalf) == nil)
    }

    @Test("Caracterización: una moneda desconocida se interpreta como DOP")
    func unknownCurrencyCurrentlyFallsBackToDOP() {
        let rule = BudgetRule(categoryID: UUID(), month: TestDates.date(), limit: 3,
                              firstHalfAmount: 1, secondHalfAmount: 2, currencyCode: "EUR")
        #expect(rule.currency == .dop)
        #expect(rule.amount(for: .firstHalf) == 1)
    }
}
