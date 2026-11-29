import Foundation

nonisolated struct YearMonth: Hashable, Codable, Comparable {
    let year: Int
    let month: Int

    init?(year: Int, month: Int) {
        guard (1...9999).contains(year), (1...12).contains(month) else { return nil }
        self.year = year
        self.month = month
    }

    init?(_ date: Date, calendar: Calendar = MonthCalendar.financial) {
        let parts = calendar.dateComponents([.era, .year, .month], from: date)
        guard parts.era == 1, let year = parts.year, let month = parts.month else { return nil }
        self.init(year: year, month: month)
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let year = try values.decode(Int.self, forKey: .year)
        let month = try values.decode(Int.self, forKey: .month)
        guard let valid = Self(year: year, month: month) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                   debugDescription: "Invalid year or month"))
        }
        self = valid
    }

    func addingMonths(_ count: Int) -> Self? {
        let (offset, overflow) = ((year - 1) * 12 + month - 1).addingReportingOverflow(count)
        guard !overflow, offset >= 0 else { return nil }
        return Self(year: offset / 12 + 1, month: offset % 12 + 1)
    }

    func start(in calendar: Calendar = MonthCalendar.financial) -> Date? {
        calendar.date(from: DateComponents(year: year, month: month, day: 1))
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.year, lhs.month) < (rhs.year, rhs.month)
    }
}

nonisolated enum MonthCalendar {
    static let financial: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Santo_Domingo")!
        return calendar
    }()

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    // Old rules saved first-of-month midnight in the device's time zone.
    // UTC+14 is the earliest such instant. Shifting by 14 hours puts all
    // those boundaries in the intended UTC month, including new DOP rules.
    static func storedBudgetMonth(_ date: Date) -> YearMonth? {
        YearMonth(date.addingTimeInterval(14 * 3600), calendar: utc)
    }

    static let monthFormat = Date.FormatStyle(calendar: financial, timeZone: financial.timeZone)
        .month(.wide).year()
    static let dayFormat = Date.FormatStyle(calendar: financial, timeZone: financial.timeZone)
        .day().month(.abbreviated).year()

    static func startOfMonth(_ date: Date, calendar: Calendar = financial) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? date
    }

    static func contains(_ date: Date, in month: Date, calendar: Calendar = financial) -> Bool {
        calendar.isDate(date, equalTo: month, toGranularity: .month)
    }

    static func addingMonths(_ value: Int, to month: Date, calendar: Calendar = financial) -> Date? {
        YearMonth(month, calendar: calendar)?.addingMonths(value)?.start(in: calendar)
    }
}
