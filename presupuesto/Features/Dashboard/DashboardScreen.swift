import SwiftUI

struct DashboardScreen: View {
    let store: FinanceStore
    @Binding var month: Date
    var showBudgets: () -> Void = {}
    var showMovements: () -> Void = {}
    var addMovement: () -> Void = {}
    @State private var editing: Movement?

    var body: some View {
        let period = store.periodSummary(in: month, period: .month)
        let summary = period.totals
        List {
            Section { MonthPicker(month: $month) }
            Section {
                BalanceCard(income: summary.actualIncome,
                            expense: summary.actualExpense)
                .listRowBackground(Color.teal.opacity(0.1))
            }
            Section("Presupuesto") {
                Button(action: showBudgets) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(summary.isPartial ? "Planificación parcial" : "Saldo planificado")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Text(Money.text(summary.plannedBalance)).font(.title2.bold())
                        Text("Ingresos esperados: \(Money.text(summary.expectedIncome)) · Gastos asignados: \(Money.text(summary.assignedExpense))")
                            .font(.caption).foregroundStyle(.secondary)
                        Text("Ver presupuesto").font(.caption).foregroundStyle(.teal)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
            Section("Últimos movimientos") {
                let recent = Array(store.movements(in: month).prefix(5))
                if recent.isEmpty {
                    ContentUnavailableView("Tu mes empieza aquí",
                        systemImage: "wallet.bifold",
                        description: Text("Añade tu primer ingreso o gasto con el botón +."))
                }
                ForEach(recent) { movement in
                    Button { editing = movement } label: {
                        MovementRow(movement: movement, category: period.categories.byID[movement.categoryID],
                                    categoryTitle: period.categories.title(movement.categoryID),
                                    appearance: period.categories.byID[movement.categoryID].map { period.categories.appearance(for: $0) })
                    }
                    .buttonStyle(.plain)
                }
            }
            Section {
                Label("Tus registros se guardan en este dispositivo.", systemImage: "internaldrive")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .safeAreaInset(edge: .bottom, alignment: .center, spacing: 0) {
            DashboardQuickActions(showMovements: showMovements,
                                  addMovement: addMovement, showBudgets: showBudgets)
                .padding(.vertical, 8)
        }
        .sheet(item: $editing) { MovementEditor(store: store, movement: $0, initialDate: month) }
    }
}

#Preview("Inicio") {
    @Previewable @State var store = BudgetPreviewData.makeStore()
    @Previewable @State var month = Date()

    NavigationStack {
        DashboardScreen(store: store, month: $month)
    }
    .tint(.teal)
    .environment(\.locale, Locale(identifier: "es_DO"))
}
