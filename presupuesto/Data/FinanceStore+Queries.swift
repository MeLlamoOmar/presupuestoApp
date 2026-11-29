import Foundation

extension FinanceStore {
    func category(_ id: UUID) -> FinanceCategory? {
        data.categories.first { $0.id == id }
    }

    func appearance(for category: FinanceCategory) -> CategoryAppearance {
        let source: FinanceCategory
        if category.inheritsAppearance == true,
           let parentID = category.parentID, let parent = self.category(parentID) {
            source = parent
        } else {
            source = category
        }
        return CategoryAppearance(symbol: source.symbol,
                                  color: CategoryColor(rawValue: source.colorCode ?? "") ?? .teal)
    }

    func children(of categoryID: UUID) -> [FinanceCategory] {
        data.categories.filter { $0.parentID == categoryID }
    }

    func rootCategories(kind: MovementKind? = nil) -> [FinanceCategory] {
        data.categories.filter { $0.parentID == nil && (kind == nil || $0.kind == kind) }
    }

    func orderedCategories(kind: MovementKind? = nil) -> [FinanceCategory] {
        rootCategories(kind: kind).flatMap { [$0] + children(of: $0.id) }
    }

    func selectableCategories(kind: MovementKind? = nil) -> [FinanceCategory] {
        orderedCategories(kind: kind).filter { !$0.isArchived && children(of: $0.id).isEmpty }
    }

    func categoryTitle(_ id: UUID) -> String {
        guard let category = category(id) else { return "Categoría" }
        if let parentID = category.parentID, let parent = self.category(parentID) {
            return "\(parent.name) › \(category.name)"
        }
        return category.name
    }

    func categoryIDs(including id: UUID) -> Set<UUID> {
        Set([id] + children(of: id).map(\.id))
    }

    func movements(in month: Date, period: BudgetPeriod = .month) -> [Movement] {
        data.movements.filter { period.contains($0.date, in: month) }
            .sorted { $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date > $1.date }
    }

    func total(_ kind: MovementKind, in month: Date, categoryID: UUID? = nil,
               period: BudgetPeriod = .month) -> Decimal {
        let ids = categoryID.map { categoryIDs(including: $0) }
        return movements(in: month, period: period).filter {
            $0.kind == kind && (ids?.contains($0.categoryID) ?? true)
        }.reduce(Decimal.zero) { $0 + $1.amount }
    }

    func budget(for categoryID: UUID, month: Date) -> BudgetRule? {
        let start = MonthCalendar.startOfMonth(month)
        guard let latest = data.budgets.filter({ $0.categoryID == categoryID && $0.month <= start })
            .max(by: { $0.month < $1.month }),
              latest.endsBefore.map({ start < $0 }) ?? true else { return nil }
        return latest
    }

    func limit(for categoryID: UUID, month: Date, period: BudgetPeriod = .month) -> Decimal? {
        let amounts = categoryIDs(including: categoryID).compactMap {
            budget(for: $0, month: month)?.amount(for: period)
        }
        return amounts.isEmpty ? nil : amounts.reduce(Decimal.zero, +)
    }

    func budgetSummary(in month: Date, period: BudgetPeriod) -> BudgetSummary {
        var summary = BudgetSummary()
        for category in data.categories where children(of: category.id).isEmpty {
            guard let rule = budget(for: category.id, month: month) else {
                if !category.isArchived { summary.unplannedCount += 1 }
                continue
            }
            if !rule.isDistributed { summary.pendingDistributionCount += 1 }
            guard let amount = rule.amount(for: period) else { continue }
            if category.kind == .income {
                summary.expectedIncome += amount
            } else {
                summary.assignedExpense += amount
            }
        }
        summary.actualIncome = total(.income, in: month, period: period)
        summary.actualExpense = total(.expense, in: month, period: period)
        return summary
    }
}
