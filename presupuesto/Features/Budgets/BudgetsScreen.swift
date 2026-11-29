import SwiftUI

struct BudgetsScreen: View {
    let store: FinanceStore
    @Binding var month: Date
    @State private var period = BudgetPeriod.month
    @State private var selected: FinanceCategory?

    var body: some View {
        let summary = store.periodSummary(in: month, period: period)
        List {
            Section {
                MonthPicker(month: $month)
                Picker("Periodo", selection: $period) {
                    ForEach(BudgetPeriod.allCases) { period in
                        Text(period.title).tag(period)
                    }
                }
                .pickerStyle(.segmented)
                Text(period.detail).font(.caption).foregroundStyle(.secondary)
            }
            Section("Resumen del periodo") {
                BudgetSummaryCard(summary: summary.totals)
            }
            BudgetCategorySection(summary: summary, kind: .income,
                                  period: period, selected: $selected)
            BudgetCategorySection(summary: summary, kind: .expense,
                                  period: period, selected: $selected)
            Section {
                Text("El alcance del cambio determina en qué meses se aplica. Cada quincena conserva su asignación, sin trasladar sobrantes ni excesos.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .sheet(item: $selected) { category in
            BudgetEditor(store: store, category: category, month: month)
        }
    }
}

private struct BudgetCategorySection: View {
    let summary: PeriodSummary
    let kind: MovementKind
    let period: BudgetPeriod
    @Binding var selected: FinanceCategory?

    var body: some View {
        Section(kind == .income ? "Ingresos esperados" : "Gastos presupuestados") {
            let roots = summary.visibleCategories(kind: kind)
            ForEach(roots) { category in
                BudgetCategoryGroup(summary: summary, category: category,
                                    period: period, selected: $selected)
            }
        }
    }
}

private struct BudgetCategoryGroup: View {
    let summary: PeriodSummary
    let category: FinanceCategory
    let period: BudgetPeriod
    @Binding var selected: FinanceCategory?

    var body: some View {
        let children = summary.visibleCategories(parentID: category.id, kind: category.kind)
        if summary.categories.children(of: category.id).isEmpty {
            BudgetCategoryButton(summary: summary, category: category,
                                 period: period, selected: $selected)
        } else {
            let amounts = summary.amounts(for: category)
            let rules = children.compactMap { summary.rules[$0.id] }
            let plannedCount = children.filter {
                summary.amounts(for: $0).planned != nil
            }.count
            DisclosureGroup {
                if children.isEmpty {
                    Text("Las subcategorías están archivadas. Puedes restaurarlas desde Categorías.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(children) { child in
                    BudgetCategoryButton(summary: summary, category: child,
                                         period: period, selected: $selected)
                    .padding(.leading, 8)
                }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    BudgetRow(category: category,
                              actual: amounts.actual,
                              planned: amounts.planned,
                              pendingDistribution: rules.contains { !$0.isDistributed },
                              appearance: summary.categories.appearance(for: category),
                              isGroup: true, isPartial: plannedCount < children.count)
                    Text(children.isEmpty ? "Sin subcategorías activas en este periodo" : plannedCount < children.count
                         ? "Total parcial · \(plannedCount) de \(children.count) subcategorías planificadas"
                         : "Total de \(children.count) subcategorías")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct BudgetCategoryButton: View {
    let summary: PeriodSummary
    let category: FinanceCategory
    let period: BudgetPeriod
    @Binding var selected: FinanceCategory?

    var body: some View {
        let rule = summary.rules[category.id]
        let amounts = summary.amounts(for: category)
        Button { selected = category } label: {
            BudgetRow(category: category,
                      actual: amounts.actual,
                      planned: amounts.planned,
                      pendingDistribution: rule.map { !$0.isDistributed } ?? false,
                      sourceAmount: rule?.sourceAmount(for: period),
                      sourceCurrency: rule?.currency ?? .dop,
                      exchangeRate: rule?.exchangeRate,
                      appearance: summary.categories.appearance(for: category))
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(category.isArchived || !summary.categories.children(of: category.id).isEmpty)
        .accessibilityHint("Editar importes por quincena")
    }
}

#Preview("Planificación por quincenas") {
    @Previewable @State var store = BudgetPreviewData.makeStore()
    @Previewable @State var month = Date()

    NavigationStack {
        BudgetsScreen(store: store, month: $month)
            .navigationTitle("Presupuestos")
    }
    .tint(.teal)
    .environment(\.locale, Locale(identifier: "es_DO"))
}
