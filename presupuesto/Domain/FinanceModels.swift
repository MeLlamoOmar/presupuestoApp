import Foundation

nonisolated enum MovementKind: String, Codable, CaseIterable, Identifiable {
    case expense, income
    var id: String { rawValue }
    var title: String { self == .expense ? "Gasto" : "Ingreso" }
}

nonisolated struct FinanceCategory: Identifiable, Codable, Equatable {
    private(set) var id = UUID()
    var name: String
    var kind: MovementKind
    var symbol: String
    var parentID: UUID? = nil
    var preferredCurrencyCode: String? = nil
    var colorCode: String? = nil
    // nil preserves the independent appearance of categories saved before this feature.
    var inheritsAppearance: Bool? = nil
    var archivedAt: Date? = nil
    var archiveBatchID: UUID? = nil
    var isArchived: Bool { archivedAt != nil }

    var preferredCurrency: BudgetCurrency {
        BudgetCurrency(rawValue: preferredCurrencyCode ?? "DOP") ?? .dop
    }
}

nonisolated struct Movement: Identifiable, Codable, Equatable {
    private(set) var id = UUID()
    var kind: MovementKind
    var amount: Decimal
    var date: Date
    var categoryID: UUID
    var note: String
}

nonisolated struct BudgetRule: Identifiable, Codable, Equatable {
    private(set) var id = UUID()
    var categoryID: UUID
    var month: Date
    var limit: Decimal
    var firstHalfAmount: Decimal? = nil
    var secondHalfAmount: Decimal? = nil
    var currencyCode: String? = nil
    var exchangeRate: Decimal? = nil
    // Exclusive month boundary; ending a rule never revives an older rule.
    var endsBefore: Date? = nil

    var currency: BudgetCurrency { BudgetCurrency(rawValue: currencyCode ?? "DOP") ?? .dop }

    var isDistributed: Bool { firstHalfAmount != nil && secondHalfAmount != nil }

    func sourceAmount(for period: BudgetPeriod) -> Decimal? {
        switch period {
        case .month:
            if let firstHalfAmount, let secondHalfAmount { return firstHalfAmount + secondHalfAmount }
            return currency == .dop ? limit : nil
        case .firstHalf: return isDistributed ? firstHalfAmount : nil
        case .secondHalf: return isDistributed ? secondHalfAmount : nil
        }
    }

    // Limits and comparisons are always in DOP; entered amounts retain their original currency.
    func amount(for period: BudgetPeriod) -> Decimal? {
        if period == .month { return limit }
        guard let original = sourceAmount(for: period) else { return nil }
        if currency == .dop { return original }
        guard let exchangeRate, exchangeRate > 0 else { return nil }
        return Money.convertToDOP(original, rate: exchangeRate)
    }

}

nonisolated struct FinanceData: Codable, Equatable {
    var categories: [FinanceCategory] = []
    var movements: [Movement] = []
    var budgets: [BudgetRule] = []
    var usdToDOPRate: Decimal? = nil
}
