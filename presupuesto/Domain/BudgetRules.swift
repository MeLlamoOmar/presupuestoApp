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
        guard let selected = YearMonth(month), let start = selected.start() else {
            throw FinanceDomainError.invalidBudgetAmount
        }
        let affected = data.budgets.filter {
            guard $0.categoryID == categoryID, let key = MonthCalendar.storedBudgetMonth($0.month) else {
                return false
            }
            return key >= selected && (scope == .replaceFutureRules || key == selected)
        }
        if scope == .replaceFutureRules && !affected.isEmpty && !confirmedReplacement {
            throw FinanceDomainError.budgetReplacementRequiresConfirmation
        }
        var changes = FinanceChanges(budgets: affected.map { .delete($0.id) })
        var endsBefore: Date?
        if scope == .currentMonthOnly {
            guard let nextKey = selected.addingMonths(1), let next = nextKey.start() else {
                throw FinanceDomainError.invalidBudgetAmount
            }
            endsBefore = next
            // Preserve exactly the rule that would have applied next month, including
            // its expiration and conversion rate. Explicit rules already resume on their own.
            if let original = effective(for: categoryID, month: next), MonthCalendar.storedBudgetMonth(original.month) != nextKey {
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
        guard let month = YearMonth(month) else { return nil }
        var latest: (month: YearMonth, rule: BudgetRule)?
        for rule in data.budgets where rule.categoryID == categoryID {
            guard let key = MonthCalendar.storedBudgetMonth(rule.month), key <= month else { continue }
            if latest.map({ $0.month < key }) ?? true { latest = (key, rule) }
        }
        return latest.flatMap { Self.isActive($0.rule, in: month) ? $0.rule : nil }
    }

    func limit(for categoryIDs: Set<UUID>, month: Date, period: BudgetPeriod) -> Decimal? {
        let amounts = categoryIDs.compactMap { effective(for: $0, month: month)?.amount(for: period) }
        return amounts.isEmpty ? nil : amounts.reduce(Decimal.zero, +)
    }

    func effectiveByCategory(in month: Date) -> [UUID: BudgetRule] {
        guard let month = YearMonth(month) else { return [:] }
        var latest: [UUID: (month: YearMonth, rule: BudgetRule)] = [:]
        for rule in data.budgets {
            guard let key = MonthCalendar.storedBudgetMonth(rule.month), key <= month else { continue }
            if latest[rule.categoryID].map({ $0.month < key }) ?? true {
                latest[rule.categoryID] = (key, rule)
            }
        }
        // A closed latest rule still supersedes older rules.
        return latest.mapValues(\.rule).filter { Self.isActive($0.value, in: month) }
    }

    private static func isActive(_ rule: BudgetRule, in month: YearMonth) -> Bool {
        rule.endsBefore.flatMap(MonthCalendar.storedBudgetMonth).map { month < $0 } ?? true
    }
}
