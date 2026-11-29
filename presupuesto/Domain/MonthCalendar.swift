import Foundation

nonisolated enum MonthCalendar {
    static func startOfMonth(_ date: Date, calendar: Calendar = .current) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? date
    }

    static func contains(_ date: Date, in month: Date, calendar: Calendar = .current) -> Bool {
        calendar.isDate(date, equalTo: month, toGranularity: .month)
    }

    static func addingMonths(_ value: Int, to month: Date, calendar: Calendar = .current) -> Date? {
        calendar.date(byAdding: .month, value: value, to: startOfMonth(month, calendar: calendar))
    }
}
