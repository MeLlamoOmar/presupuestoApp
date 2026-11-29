import SwiftUI

struct BudgetsScreen: View {
    let store: FinanceStore
    @Binding var month: Date
    @State private var period = BudgetPeriod.month
    @State private var selected: FinanceCategory?

    var body: some View {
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
                BudgetSummaryCard(summary: store.budgetSummary(in: month, period: period))
            }
            BudgetCategorySection(store: store, kind: .income, month: month,
                                  period: period, selected: $selected)
            BudgetCategorySection(store: store, kind: .expense, month: month,
                                  period: period, selected: $selected)
            Section {
                Text("Los importes se repiten cada mes hasta cambiarlos. Cada quincena conserva su asignación, sin trasladar sobrantes ni excesos.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .sheet(item: $selected) { category in
            BudgetEditor(store: store, category: category, month: month)
        }
    }
}

private struct BudgetCategorySection: View {
    let store: FinanceStore
    let kind: MovementKind
    let month: Date
    let period: BudgetPeriod
    @Binding var selected: FinanceCategory?

    var body: some View {
        Section(kind == .income ? "Ingresos esperados" : "Gastos presupuestados") {
            let roots = store.budgetCategories(in: month, kind: kind)
            ForEach(roots) { category in
                BudgetCategoryGroup(store: store, category: category, month: month,
                                    period: period, selected: $selected)
            }
        }
    }
}

private struct BudgetCategoryGroup: View {
    let store: FinanceStore
    let category: FinanceCategory
    let month: Date
    let period: BudgetPeriod
    @Binding var selected: FinanceCategory?

    var body: some View {
        let children = store.budgetCategories(in: month, parentID: category.id, kind: category.kind)
        if store.children(of: category.id).isEmpty {
            BudgetCategoryButton(store: store, category: category, month: month,
                                 period: period, selected: $selected)
        } else {
            let rules = children.compactMap { store.budget(for: $0.id, month: month) }
            let plannedCount = children.filter {
                store.budget(for: $0.id, month: month)?.amount(for: period) != nil
            }.count
            DisclosureGroup {
                if children.isEmpty {
                    Text("Las subcategorías están archivadas. Puedes restaurarlas desde Categorías.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(children) { child in
                    BudgetCategoryButton(store: store, category: child, month: month,
                                         period: period, selected: $selected)
                    .padding(.leading, 8)
                }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    BudgetRow(category: category,
                              actual: store.total(category.kind, in: month, categoryID: category.id, period: period),
                              planned: store.limit(for: category.id, month: month, period: period),
                              pendingDistribution: rules.contains { !$0.isDistributed },
                              appearance: store.appearance(for: category),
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
    let store: FinanceStore
    let category: FinanceCategory
    let month: Date
    let period: BudgetPeriod
    @Binding var selected: FinanceCategory?

    var body: some View {
        let rule = store.budget(for: category.id, month: month)
        Button { selected = category } label: {
            BudgetRow(category: category,
                      actual: store.total(category.kind, in: month, categoryID: category.id, period: period),
                      planned: store.limit(for: category.id, month: month, period: period),
                      pendingDistribution: rule.map { !$0.isDistributed } ?? false,
                      sourceAmount: rule?.sourceAmount(for: period),
                      sourceCurrency: rule?.currency ?? .dop,
                      exchangeRate: rule?.exchangeRate,
                      appearance: store.appearance(for: category))
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(category.isArchived || !store.children(of: category.id).isEmpty)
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
