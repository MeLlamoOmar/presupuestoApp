import SwiftUI

struct DashboardScreen: View {
    let store: FinanceStore
    @Binding var month: Date
    var showBudgets: () -> Void = {}
    @State private var editing: Movement?

    var body: some View {
        List {
            Section { MonthPicker(month: $month) }
            Section {
                BalanceCard(income: store.total(.income, in: month),
                            expense: store.total(.expense, in: month))
                .listRowBackground(Color.teal.opacity(0.1))
            }
            Section("Presupuesto") {
                let summary = store.budgetSummary(in: month, period: .month)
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
                        MovementRow(movement: movement, category: store.category(movement.categoryID),
                                    categoryTitle: store.categoryTitle(movement.categoryID),
                                    appearance: store.category(movement.categoryID).map { store.appearance(for: $0) })
                    }
                    .buttonStyle(.plain)
                }
            }
            Section {
                Label("Tus registros se guardan en este dispositivo.", systemImage: "internaldrive")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .sheet(item: $editing) { MovementEditor(store: store, movement: $0, initialDate: month) }
    }
}

#Preview("Inicio") {
    @Previewable @State var store = FinanceStore.preview()
    @Previewable @State var month = Date()

    NavigationStack {
        DashboardScreen(store: store, month: $month)
            .navigationTitle("Mis finanzas")
    }
    .tint(.teal)
    .environment(\.locale, Locale(identifier: "es_DO"))
}
