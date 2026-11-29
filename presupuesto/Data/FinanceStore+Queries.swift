import Foundation

extension FinanceStore {
    func category(_ id: UUID) -> FinanceCategory? {
        data.categories.first { $0.id == id }
    }

    func appearance(for category: FinanceCategory) -> CategoryAppearance {
        categoryAppearance(category, parent: category.parentID.flatMap(self.category))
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
        return categoryLabel(category, parent: category.parentID.flatMap(self.category))
    }

    func categoryIDs(including id: UUID) -> Set<UUID> {
        Set([id] + children(of: id).map(\.id))
    }

    func movements(in month: Date, period: BudgetPeriod = .month) -> [Movement] {
        unsortedMovements(in: month, period: period).sorted(by: Self.movementOrder)
    }

    func unsortedMovements(in month: Date, period: BudgetPeriod = .month) -> [Movement] {
        guard let interval = period.interval(in: month) else { return [] }
        return data.movements.filter { $0.date >= interval.start && $0.date < interval.end }
    }

    nonisolated static func movementOrder(_ lhs: Movement, _ rhs: Movement) -> Bool {
        lhs.date == rhs.date ? lhs.id.uuidString < rhs.id.uuidString : lhs.date > rhs.date
    }

    func total(_ kind: MovementKind, in month: Date, categoryID: UUID? = nil,
               period: BudgetPeriod = .month) -> Decimal {
        let ids = categoryID.map { categoryIDs(including: $0) }
        return PeriodSummary.movementTotal(data.movements, kind: kind, in: month, period: period, categoryIDs: ids)
    }

    func budget(for categoryID: UUID, month: Date) -> BudgetRule? {
        BudgetRules(data: data).effective(for: categoryID, month: month)
    }

    func limit(for categoryID: UUID, month: Date, period: BudgetPeriod = .month) -> Decimal? {
        BudgetRules(data: data).limit(for: categoryIDs(including: categoryID), month: month, period: period)
    }

    func budgetSummary(in month: Date, period: BudgetPeriod) -> BudgetSummary {
        periodSummary(in: month, period: period).totals
    }

    func periodSummary(in month: Date, period: BudgetPeriod) -> PeriodSummary {
        PeriodSummary(data: data, month: month, period: period)
    }
    func budgetCategories(in month: Date, parentID: UUID? = nil, kind: MovementKind) -> [FinanceCategory] {
        periodSummary(in: month, period: .month).visibleCategories(parentID: parentID, kind: kind)
    }
}
