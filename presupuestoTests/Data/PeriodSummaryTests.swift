import Foundation
import Testing

@Suite("Agregaciones por periodo", .serialized)
@MainActor
struct PeriodSummaryTests {
    @Test(arguments: BudgetPeriod.allCases)
    func matchesPreviousQueries(period: BudgetPeriod) {
        let month = TestDates.storeDate()
        let data = sample(month: month, count: 120)
        let expected = reference(data, month: month, period: period)
        let result = PeriodSummary(data: data, month: month, period: period)
        #expect(signature(result, data: data) == expected)
        let archive = data.categories[3]
        #expect(result.visibleCategories(parentID: archive.parentID, kind: .expense).contains(archive))
        if period == .firstHalf {
            #expect(result.amounts(for: archive).actual == 0)
            #expect(result.amounts(for: archive).planned == nil)
        }
        #expect(result.rules[data.categories[4].id] == nil)
        let zero = data.categories[5]
        #expect(result.amounts(for: zero).planned == 0)
        #expect(result.amounts(for: zero).excess == result.amounts(for: zero).actual)
        let unused = data.categories[6]
        #expect(result.amounts(for: unused).remaining == (period == .secondHalf ? 0 : 100))
        #expect(result.amounts(for: unused).excess == 0)
    }

    @Test(arguments: [100, 1_000, 10_000])
    func compareSyntheticWorkloads(count: Int) {
        let month = TestDates.storeDate()
        let data = sample(month: month, count: count)
        let clock = ContinuousClock()
        var previous: [Duration] = []
        var current: [Duration] = []
        for _ in 0..<3 {
            let start = clock.now
            let expected = reference(data, month: month, period: .firstHalf)
            previous.append(start.duration(to: clock.now))
            let next = clock.now
            let result = PeriodSummary(data: data, month: month, period: .firstHalf)
            let actual = signature(result, data: data)
            current.append(next.duration(to: clock.now))
            #expect(actual == expected)
        }
        print("PERIOD BENCHMARK \(count): previous=\(previous.sorted()[1]) current=\(current.sorted()[1])")
    }

    private struct Result: Equatable {
        var totals: [Decimal]
        var counts: [Int]
        var actual: [Decimal]
        var planned: [Decimal?]
        var visible: [Bool]
    }

    private func signature(_ summary: PeriodSummary, data: FinanceData) -> Result {
        let totals = summary.totals
        return Result(totals: [totals.actualIncome, totals.actualExpense, totals.expectedIncome, totals.assignedExpense],
                      counts: [totals.unplannedCount, totals.pendingDistributionCount],
                      actual: data.categories.map { summary.amounts(for: $0).actual },
                      planned: data.categories.map { summary.amounts(for: $0).planned },
                      visible: data.categories.map { category in
                          summary.visibleCategories(parentID: category.parentID, kind: category.kind).contains(category)
                      })
    }

    // Reference implementation from before the switch to shared period aggregation.
    private func reference(_ data: FinanceData, month: Date, period: BudgetPeriod) -> Result {
        let start = MonthCalendar.startOfMonth(month)
        func ids(_ category: FinanceCategory) -> Set<UUID> {
            Set([category.id] + data.categories.filter { $0.parentID == category.id }.map(\.id))
        }
        func total(_ kind: MovementKind, _ categoryIDs: Set<UUID>? = nil, _ window: BudgetPeriod) -> Decimal {
            data.movements.filter { window.contains($0.date, in: month) }
                .sorted(by: FinanceStore.movementOrder)
                .filter { $0.kind == kind && (categoryIDs?.contains($0.categoryID) ?? true) }
                .reduce(0) { $0 + $1.amount }
        }
        func rule(_ id: UUID) -> BudgetRule? {
            guard let latest = data.budgets.filter({ $0.categoryID == id && $0.month <= start })
                .max(by: { $0.month < $1.month }), latest.endsBefore.map({ start < $0 }) ?? true else {
                return nil
            }
            return latest
        }
        var summary = BudgetSummary()
        for category in data.categories where ids(category).count == 1 {
            guard let budget = rule(category.id) else {
                if !category.isArchived { summary.unplannedCount += 1 }
                continue
            }
            if !budget.isDistributed { summary.pendingDistributionCount += 1 }
            guard let amount = budget.amount(for: period) else { continue }
            if category.kind == .income { summary.expectedIncome += amount }
            else { summary.assignedExpense += amount }
        }
        return Result(totals: [total(.income, nil, period), total(.expense, nil, period),
                               summary.expectedIncome, summary.assignedExpense],
                      counts: [summary.unplannedCount, summary.pendingDistributionCount],
                      actual: data.categories.map { total($0.kind, ids($0), period) },
                      planned: data.categories.map { category in
                          let amounts = ids(category).compactMap { rule($0)?.amount(for: period) }
                          return amounts.isEmpty ? nil : amounts.reduce(0, +)
                      },
                      visible: data.categories.map { category in
                          !category.isArchived || ids(category).contains { rule($0) != nil } ||
                              total(category.kind, ids(category), .month) != 0
                      })
    }

    private func sample(month: Date, count: Int) -> FinanceData {
        let group = FinanceCategory(name: "Grupo", kind: .expense, symbol: "tag")
        let child = FinanceCategory(name: "USD", kind: .expense, symbol: "tag", parentID: group.id)
        let income = FinanceCategory(name: "Ingreso", kind: .income, symbol: "tag")
        let archive = FinanceCategory(name: "Archivo", kind: .expense, symbol: "tag",
                                      parentID: group.id, archivedAt: month)
        let expired = FinanceCategory(name: "Vencido", kind: .expense, symbol: "tag")
        let zero = FinanceCategory(name: "Cero", kind: .expense, symbol: "tag")
        let unused = FinanceCategory(name: "Disponible", kind: .expense, symbol: "tag")
        let categories = [group, child, income, archive, expired, zero, unused]
        let days = [TestDates.storeDate(2023, 12, 31), month, TestDates.storeDate(2024, 1, 15),
                    TestDates.storeDate(2024, 1, 16), TestDates.storeDate(2024, 1, 31),
                    TestDates.storeDate(2024, 2)]
        let movements = (0..<(count - 1)).map { i in
            let category = [child, income, zero][i % 3]
            return Movement(kind: category.kind, amount: Decimal(i % 300 + 1) / 100,
                            date: days[(i / 3) % days.count], categoryID: category.id, note: "")
        } + [Movement(kind: .expense, amount: 1, date: days[3], categoryID: archive.id, note: "")]
        let older = TestDates.storeDate(2023, 11)
        let rules = [
            BudgetRule(categoryID: child.id, month: older, limit: decimal("0.02"),
                       firstHalfAmount: decimal("0.01"), secondHalfAmount: decimal("0.01"),
                       currencyCode: "USD", exchangeRate: decimal("0.5")),
            BudgetRule(categoryID: income.id, month: month, limit: 125),
            BudgetRule(categoryID: expired.id, month: older, limit: 10),
            BudgetRule(categoryID: expired.id, month: TestDates.storeDate(2023, 12), limit: 20, endsBefore: month),
            BudgetRule(categoryID: zero.id, month: month, limit: 0, firstHalfAmount: 0, secondHalfAmount: 0),
            BudgetRule(categoryID: unused.id, month: month, limit: 100, firstHalfAmount: 100, secondHalfAmount: 0)
        ]
        return FinanceData(categories: categories, movements: movements, budgets: rules, usdToDOPRate: 75)
    }
}
