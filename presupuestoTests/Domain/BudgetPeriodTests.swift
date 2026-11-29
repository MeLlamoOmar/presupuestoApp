import Foundation
import Testing

@Suite("BudgetPeriod: límites del calendario")
nonisolated struct BudgetPeriodTests {
    @Test(arguments: [(2023, 2, 28), (2024, 2, 29), (2000, 2, 29), (2100, 2, 28),
                      (2024, 4, 30), (2024, 1, 31), (2024, 12, 31)])
    func periodsPartitionEntireMonth(year: Int, month: Int, days: Int) throws {
        let calendar = TestDates.calendar()
        let first = TestDates.date(year, month, calendar: calendar)
        let middle = TestDates.date(year, month, 16, calendar: calendar)
        let next = try #require(calendar.date(byAdding: .month, value: 1, to: first))

        let whole = try #require(BudgetPeriod.month.interval(in: first, calendar: calendar))
        let early = try #require(BudgetPeriod.firstHalf.interval(in: first, calendar: calendar))
        let late = try #require(BudgetPeriod.secondHalf.interval(in: first, calendar: calendar))

        #expect(whole.start == first)
        #expect(whole.end == next)
        #expect(early.start == first)
        #expect(early.end == middle)
        #expect(late.start == middle)
        #expect(late.end == next)
        #expect(calendar.dateComponents([.day], from: first, to: next).day == days)
        for day in 1...days {
            let date = TestDates.date(year, month, day, hour: 12, calendar: calendar)
            #expect(BudgetPeriod.month.contains(date, in: first, calendar: calendar))
            #expect(BudgetPeriod.firstHalf.contains(date, in: first, calendar: calendar) == (day <= 15))
            #expect(BudgetPeriod.secondHalf.contains(date, in: first, calendar: calendar) == (day >= 16))
        }
    }

    @Test(arguments: [(15, 23, 59, 59, true), (16, 0, 0, 0, false)])
    func transitionAtMidnightOnSixteenth(day: Int, hour: Int, minute: Int, second: Int,
                                        belongsToFirst: Bool) {
        let calendar = TestDates.calendar()
        let month = TestDates.date()
        let date = TestDates.date(2024, 1, day, hour: hour, minute: minute, second: second)
        let first = BudgetPeriod.firstHalf.contains(date, in: month, calendar: calendar)
        let secondHalf = BudgetPeriod.secondHalf.contains(date, in: month, calendar: calendar)
        #expect(first == belongsToFirst)
        #expect(secondHalf == !belongsToFirst)
    }

    @Test(arguments: BudgetPeriod.allCases)
    func startIsInclusiveAndEndIsExclusive(period: BudgetPeriod) throws {
        let calendar = TestDates.calendar()
        let month = TestDates.date(2024, 12)
        let interval = try #require(period.interval(in: month, calendar: calendar))
        #expect(period.contains(interval.start, in: month, calendar: calendar))
        #expect(period.contains(interval.end.addingTimeInterval(-1), in: month, calendar: calendar))
        #expect(!period.contains(interval.start.addingTimeInterval(-1), in: month, calendar: calendar))
        #expect(!period.contains(interval.end, in: month, calendar: calendar))
    }

    @Test
    func decemberTransitionsToJanuaryOfNextYear() {
        let calendar = TestDates.calendar()
        let december = TestDates.date(2024, 12)
        let january = TestDates.date(2025, 1)
        let next = MonthCalendar.addingMonths(1, to: december, calendar: calendar)
        #expect(next == january)
        #expect(!BudgetPeriod.month.contains(january, in: december, calendar: calendar))
        #expect(BudgetPeriod.firstHalf.contains(january, in: january, calendar: calendar))
        #expect(MonthCalendar.addingMonths(-1, to: january, calendar: calendar) == december)
    }

    @Test(arguments: [3, 11])
    func daylightSavingMonthsUseCalendarDays(month: Int) throws {
        let calendar = TestDates.calendar(timeZone: "America/New_York")
        let start = TestDates.date(2024, month, calendar: calendar)
        let middle = TestDates.date(2024, month, 16, calendar: calendar)
        let early = try #require(BudgetPeriod.firstHalf.interval(in: start, calendar: calendar))
        #expect(early.end == middle)
        #expect(!BudgetPeriod.firstHalf.contains(middle, in: start, calendar: calendar))
        #expect(BudgetPeriod.secondHalf.contains(middle, in: start, calendar: calendar))
    }
}
