import SwiftUI

struct DashboardQuickActions: View {
    let showMovements: () -> Void
    let addMovement: () -> Void
    let showBudgets: () -> Void
    @ScaledMetric(relativeTo: .body) private var buttonSize = 44

    var body: some View {
        HStack(spacing: 12) {
            Button(action: showMovements) {
                Label("Movimientos", systemImage: "arrow.up.arrow.down")
                    .frame(width: min(buttonSize, 52), height: min(buttonSize, 52))
                    .contentShape(Capsule())
            }
            .accessibilityHint("Abre el historial del mes seleccionado")

            Button(action: addMovement) {
                Label("Añadir movimiento", systemImage: "plus")
                    .foregroundStyle(.teal)
                    .frame(width: min(buttonSize, 52), height: min(buttonSize, 52))
                    .background(.teal.opacity(0.14), in: Capsule())
                    .contentShape(Capsule())
            }
            .accessibilityHint("Registra un ingreso o un gasto")

            Button(action: showBudgets) {
                Label("Presupuestos", systemImage: "chart.bar.fill")
                    .frame(width: min(buttonSize, 52), height: min(buttonSize, 52))
                    .contentShape(Capsule())
            }
            .accessibilityHint("Abre la planificación del mes seleccionado")
        }
        .labelStyle(.iconOnly)
        .font(.title3.weight(.semibold))
        .foregroundStyle(.primary)
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .glassEffect(.regular, in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Accesos rápidos")
    }
}

#Preview("Accesos rápidos") {
    DashboardQuickActions(showMovements: {}, addMovement: {}, showBudgets: {})
        .padding()
}
