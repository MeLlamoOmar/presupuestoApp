import Foundation
import Testing

@Suite("Mes financiero estable")
nonisolated struct YearMonthTests {
    @Test(arguments: [(2024, 0), (2024, 13), (0, 1), (10000, 1)])
    func rejectsInvalidComponents(year: Int, month: Int) {
        #expect(YearMonth(year: year, month: month) == nil)
    }

    @Test
    func validatesDecodedMonthsAndNavigatesAcrossYears() throws {
        let december = try #require(YearMonth(year: 2024, month: 12))
        let january = try #require(december.addingMonths(1))
        #expect(january == YearMonth(year: 2025, month: 1))
        #expect(january.addingMonths(-1) == december)
        #expect(december < january)
        #expect(december.addingMonths(Int.max) == nil)
        #expect(try JSONDecoder().decode(YearMonth.self, from: JSONEncoder().encode(december)) == december)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(YearMonth.self, from: Data(#"{"year":2024,"month":13}"#.utf8))
        }
    }

    @Test(arguments: [(2023, 28), (2024, 29)])
    func followsGregorianLeapYears(year: Int, days: Int) throws {
        let february = try #require(YearMonth(year: year, month: 2)?.start())
        let interval = try #require(BudgetPeriod.month.interval(in: february))
        #expect(MonthCalendar.financial.dateComponents([.day], from: interval.start, to: interval.end).day == days)
    }

    @Test
    func financialMonthAndQuincenaUseSantoDomingoBoundaries() {
        let instant = TestDates.date(2025, 1, 1, hour: 3, minute: 59)
        let december = TestDates.date(2024, 12, 1, hour: 4)
        let east = TestDates.calendar(timeZone: "Pacific/Kiritimati")
        #expect(YearMonth(instant, calendar: east) == YearMonth(year: 2025, month: 1))
        #expect(YearMonth(instant) == YearMonth(year: 2024, month: 12))
        #expect(BudgetPeriod.month.contains(instant, in: december))
        #expect(!BudgetPeriod.month.contains(instant.addingTimeInterval(60), in: december))

        let boundary = TestDates.date(2024, 12, 16, hour: 4)
        #expect(BudgetPeriod.firstHalf.contains(boundary.addingTimeInterval(-1), in: december))
        #expect(!BudgetPeriod.firstHalf.contains(boundary, in: december))
        #expect(BudgetPeriod.secondHalf.contains(boundary, in: december))
    }

    @Test(arguments: ["Pacific/Kiritimati", "Pacific/Pago_Pago", "UTC", "Asia/Kathmandu",
                      "America/New_York", "America/Santo_Domingo"])
    func legacyMonthBoundariesKeepIntendedMonth(timeZone: String) throws {
        let calendar = TestDates.calendar(timeZone: timeZone)
        let category = FinanceCategory(name: "Prueba", kind: .expense, symbol: "tag")
        let original = BudgetRule(categoryID: category.id, month: TestDates.date(2024, 12, calendar: calendar),
                                  limit: 400, endsBefore: TestDates.date(2025, 2, calendar: calendar))
        let data = FinanceData(categories: [category], budgets: [original])
        let rules = BudgetRules(data: data)
        let december = TestDates.storeDate(2024, 12)
        let january = TestDates.storeDate(2025, 1)
        let february = TestDates.storeDate(2025, 2)

        #expect(rules.effective(for: category.id, month: TestDates.storeDate(2024, 11)) == nil)
        #expect(rules.effective(for: category.id, month: december) == original)
        #expect(rules.effectiveByCategory(in: january)[category.id] == original)
        #expect(rules.effective(for: category.id, month: february) == nil)
        let next = try rules.replace(id: UUID(), continuationID: UUID(), categoryID: category.id,
                                     month: december, firstHalfAmount: 25, secondHalfAmount: 25,
                                     scope: .currentMonthOnly).applying(to: data)
        #expect(next.budgets.count == 2)
        #expect(BudgetRules(data: next).effective(for: category.id, month: january)?.limit == 400)
        #expect(BudgetRules(data: next).effective(for: category.id, month: february) == nil)
    }
}
