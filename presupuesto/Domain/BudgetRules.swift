import Foundation

nonisolated enum BudgetUpdateScope: CaseIterable {
    case currentMonthOnly
    case untilNextRule
    case replaceFutureRules
}

nonisolated struct BudgetRules {
    let data: FinanceData

    func replace(id: UUID, continuationID: UUID, categoryID: UUID, month: Date,
                   firstHalfAmount: Decimal, secondHalfAmount: Decimal,
                   currency: BudgetCurrency? = nil, exchangeRate: Decimal? = nil,
                   scope: BudgetUpdateScope = .untilNextRule,
                   confirmedReplacement: Bool = false) throws -> FinanceChanges {
        try FinanceValidation.validateAmount(firstHalfAmount, allowsZero: true)
        try FinanceValidation.validateAmount(secondHalfAmount, allowsZero: true)
        guard let category = data.categories.first(where: { $0.id == categoryID }) else { throw FinanceDomainError.invalidCategory }
        guard !category.isArchived else { throw CategoryLifecycleError.archivedCategory }
        guard !data.categories.contains(where: { $0.parentID == categoryID }) else { throw FinanceDomainError.categoryHasSubcategories }
        let currency = currency ?? category.preferredCurrency
        let appliedRate: Decimal?
        let firstDOP: Decimal
        let secondDOP: Decimal
        if currency == .usd {
            guard let rate = exchangeRate ?? data.usdToDOPRate else {
                throw FinanceDomainError.missingExchangeRate
            }
            try FinanceValidation.validateExchangeRate(rate)
            appliedRate = rate
            firstDOP = Money.convertToDOP(firstHalfAmount, rate: rate)
            secondDOP = Money.convertToDOP(secondHalfAmount, rate: rate)
        } else {
            appliedRate = nil
            firstDOP = firstHalfAmount
            secondDOP = secondHalfAmount
        }
        let start = MonthCalendar.startOfMonth(month)
        let affected = data.budgets.filter {
            $0.categoryID == categoryID && $0.month >= start &&
                (scope == .replaceFutureRules || $0.month == start)
        }
        if scope == .replaceFutureRules && !affected.isEmpty && !confirmedReplacement {
            throw FinanceDomainError.budgetReplacementRequiresConfirmation
        }
        var changes = FinanceChanges(budgets: affected.map { .delete($0.id) })
        var endsBefore: Date?
        if scope == .currentMonthOnly {
            guard let next = MonthCalendar.addingMonths(1, to: start) else {
                throw FinanceDomainError.invalidBudgetAmount
            }
            endsBefore = next
            // Preserve exactly the rule that would have applied next month, including
            // its expiration and conversion rate. Explicit rules already resume on their own.
            if let original = effective(for: categoryID, month: next), original.month < next {
                changes.budgets.append(.insert(.init(id: continuationID, categoryID: categoryID, month: next,
                                                     limit: original.limit, firstHalfAmount: original.firstHalfAmount,
                                                     secondHalfAmount: original.secondHalfAmount,
                                                     currencyCode: original.currencyCode, exchangeRate: original.exchangeRate,
                                                     endsBefore: original.endsBefore)))
            }
        }
        changes.budgets.append(.insert(.init(id: id, categoryID: categoryID, month: start,
                                             limit: firstDOP + secondDOP,
                                             firstHalfAmount: firstHalfAmount,
                                             secondHalfAmount: secondHalfAmount,
                                             currencyCode: currency.rawValue, exchangeRate: appliedRate,
                                             endsBefore: endsBefore)))
        return changes
    }

    func effective(for categoryID: UUID, month: Date) -> BudgetRule? {
        let start = MonthCalendar.startOfMonth(month)
        var latest: BudgetRule?
        for candidate in data.budgets where candidate.categoryID == categoryID && candidate.month <= start {
            if Self.isNewer(candidate, than: latest) { latest = candidate }
        }
        return latest.flatMap { Self.isActive($0, at: start) ? $0 : nil }
    }

    func limit(for categoryIDs: Set<UUID>, month: Date, period: BudgetPeriod) -> Decimal? {
        let amounts = categoryIDs.compactMap { effective(for: $0, month: month)?.amount(for: period) }
        return amounts.isEmpty ? nil : amounts.reduce(Decimal.zero, +)
    }

    func effectiveByCategory(in month: Date) -> [UUID: BudgetRule] {
        let start = MonthCalendar.startOfMonth(month)
        var latest: [UUID: BudgetRule] = [:]
        for candidate in data.budgets where candidate.month <= start {
            if Self.isNewer(candidate, than: latest[candidate.categoryID]) {
                latest[candidate.categoryID] = candidate
            }
        }
        // A closed latest rule still supersedes older rules.
        return latest.filter { Self.isActive($0.value, at: start) }
    }

    private static func isNewer(_ candidate: BudgetRule, than current: BudgetRule?) -> Bool {
        current.map { $0.month < candidate.month } ?? true
    }

    private static func isActive(_ rule: BudgetRule, at start: Date) -> Bool {
        rule.endsBefore.map { start < $0 } ?? true
    }
}
