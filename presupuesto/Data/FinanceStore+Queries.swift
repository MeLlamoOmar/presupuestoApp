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
        guard let interval = period.interval(in: month) else { return 0 }
        var sum: Decimal = 0
        for movement in data.movements where movement.kind == kind &&
            movement.date >= interval.start && movement.date < interval.end &&
            (ids?.contains(movement.categoryID) ?? true) {
            sum += movement.amount
        }
        return sum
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
        periodSummary(in: month, period: period).totals
    }

    func periodSummary(in month: Date, period: BudgetPeriod) -> PeriodSummary {
        PeriodSummary(data: data, month: month, period: period)
    }
}

nonisolated func categoryAppearance(_ category: FinanceCategory, parent: FinanceCategory?) -> CategoryAppearance {
    let source = category.inheritsAppearance == true ? (parent ?? category) : category
    return CategoryAppearance(symbol: source.symbol,
                              color: CategoryColor(rawValue: source.colorCode ?? "") ?? .teal)
}

nonisolated func categoryLabel(_ category: FinanceCategory, parent: FinanceCategory?) -> String {
    parent.map { "\($0.name) › \(category.name)" } ?? category.name
}

// Built per query or view evaluation from the current snapshot.
nonisolated struct CategoryIndex {
    let byID: [UUID: FinanceCategory]
    let roots: [FinanceCategory]
    private let childrenByParent: [UUID: [FinanceCategory]]

    init(_ categories: [FinanceCategory]) {
        var byID: [UUID: FinanceCategory] = [:]
        var roots: [FinanceCategory] = []
        var children: [UUID: [FinanceCategory]] = [:]
        for category in categories {
            byID[category.id] = category
            if let parent = category.parentID {
                children[parent, default: []].append(category)
            } else {
                roots.append(category)
            }
        }
        self.byID = byID
        self.roots = roots
        self.childrenByParent = children
    }

    func children(of id: UUID) -> [FinanceCategory] { childrenByParent[id] ?? [] }

    func title(_ id: UUID) -> String {
        guard let category = byID[id] else { return "Categoría" }
        return categoryLabel(category, parent: category.parentID.flatMap { byID[$0] })
    }

    func appearance(for category: FinanceCategory) -> CategoryAppearance {
        categoryAppearance(category, parent: category.parentID.flatMap { byID[$0] })
    }
}

nonisolated struct PeriodSummary {
    private struct CategoryKey: Hashable {
        let id: UUID
        let kind: MovementKind
    }

    let totals: BudgetSummary
    let categories: CategoryIndex
    let rules: [UUID: BudgetRule]
    private let actual: [CategoryKey: Decimal]
    private let monthlyActual: [CategoryKey: Decimal]
    private let planned: [UUID: Decimal]
    private let monthlyPlanned: Set<UUID>

    init(data: FinanceData, month: Date, period: BudgetPeriod) {
        let index = CategoryIndex(data.categories)
        let start = MonthCalendar.startOfMonth(month)
        var latest: [UUID: BudgetRule] = [:]
        for rule in data.budgets where rule.month <= start {
            if latest[rule.categoryID].map({ $0.month < rule.month }) ?? true {
                latest[rule.categoryID] = rule
            }
        }
        let rules = latest.filter { $0.value.endsBefore.map { start < $0 } ?? true }
        var summary = BudgetSummary()
        var actual: [CategoryKey: Decimal] = [:]
        var monthly: [CategoryKey: Decimal] = [:]
        if let whole = BudgetPeriod.month.interval(in: month), let selected = (period == .month ? whole : period.interval(in: month)) {
            for movement in data.movements where movement.date >= whole.start && movement.date < whole.end {
                let key = CategoryKey(id: movement.categoryID, kind: movement.kind)
                let parent = index.byID[movement.categoryID]?.parentID.map {
                    CategoryKey(id: $0, kind: movement.kind)
                }
                if period != .month {
                    monthly[key, default: 0] += movement.amount
                    if let parent { monthly[parent, default: 0] += movement.amount }
                }
                guard movement.date >= selected.start && movement.date < selected.end else { continue }
                actual[key, default: 0] += movement.amount
                if let parent { actual[parent, default: 0] += movement.amount }
                if movement.kind == .income {
                    summary.actualIncome += movement.amount
                } else {
                    summary.actualExpense += movement.amount
                }
            }
        }
        var planned: [UUID: Decimal] = [:]
        var monthlyPlanned: Set<UUID> = []
        for category in data.categories {
            let isLeaf = index.children(of: category.id).isEmpty
            guard let rule = rules[category.id] else {
                if isLeaf && !category.isArchived { summary.unplannedCount += 1 }
                continue
            }
            monthlyPlanned.insert(category.id)
            if let parent = category.parentID { monthlyPlanned.insert(parent) }
            if isLeaf && !rule.isDistributed { summary.pendingDistributionCount += 1 }
            guard let amount = rule.amount(for: period) else { continue }
            planned[category.id, default: 0] += amount
            if let parent = category.parentID { planned[parent, default: 0] += amount }
            if isLeaf {
                if category.kind == .income {
                    summary.expectedIncome += amount
                } else {
                    summary.assignedExpense += amount
                }
            }
        }
        self.totals = summary
        self.categories = index
        self.rules = rules
        self.actual = actual
        self.monthlyActual = period == .month ? actual : monthly
        self.planned = planned
        self.monthlyPlanned = monthlyPlanned
    }

    func amounts(for category: FinanceCategory) -> CategoryPeriodAmounts {
        CategoryPeriodAmounts(actual: actual[CategoryKey(id: category.id, kind: category.kind), default: 0],
                              planned: planned[category.id])
    }

    func visibleCategories(parentID: UUID? = nil, kind: MovementKind) -> [FinanceCategory] {
        let candidates = parentID.map { categories.children(of: $0) } ?? categories.roots
        return candidates.filter {
            $0.kind == kind && (!$0.isArchived || monthlyPlanned.contains($0.id) ||
                monthlyActual[CategoryKey(id: $0.id, kind: kind), default: 0] != 0)
        }
    }
}
