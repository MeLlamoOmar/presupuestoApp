import Foundation

nonisolated enum BudgetPeriod: String, CaseIterable, Identifiable {
    case month, firstHalf, secondHalf

    var id: String { rawValue }

    var title: String {
        switch self {
        case .month: "Mes"
        case .firstHalf: "1.ª quincena"
        case .secondHalf: "2.ª quincena"
        }
    }

    var detail: String {
        switch self {
        case .month: "Mes completo"
        case .firstHalf: "Del día 1 al 15"
        case .secondHalf: "Del día 16 a fin de mes"
        }
    }

    func interval(in month: Date, calendar: Calendar = MonthCalendar.financial) -> DateInterval? {
        guard let whole = calendar.dateInterval(of: .month, for: month),
              let middle = calendar.date(byAdding: .day, value: 15, to: whole.start) else {
            return nil
        }
        switch self {
        case .month: return whole
        case .firstHalf: return DateInterval(start: whole.start, end: middle)
        case .secondHalf: return DateInterval(start: middle, end: whole.end)
        }
    }

    func contains(_ date: Date, in month: Date, calendar: Calendar = MonthCalendar.financial) -> Bool {
        guard let interval = interval(in: month, calendar: calendar) else { return false }
        // Half-open ranges assign midnight on the 16th to the second period only.
        return date >= interval.start && date < interval.end
    }
}

nonisolated struct BudgetSummary {
    var expectedIncome: Decimal = 0
    var assignedExpense: Decimal = 0
    var actualIncome: Decimal = 0
    var actualExpense: Decimal = 0
    var unplannedCount = 0
    var pendingDistributionCount = 0

    var plannedBalance: Decimal { expectedIncome - assignedExpense }
    var actualBalance: Decimal { actualIncome - actualExpense }
    var isPartial: Bool { unplannedCount > 0 || pendingDistributionCount > 0 }
}

nonisolated struct CategoryPeriodAmounts {
    var actual: Decimal = 0
    var planned: Decimal?

    var remaining: Decimal? { planned.map { max(0, $0 - actual) } }
    var excess: Decimal? { planned.map { max(0, actual - $0) } }
}
