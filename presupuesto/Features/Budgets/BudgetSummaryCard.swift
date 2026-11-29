import SwiftUI

struct BudgetSummaryCard: View {
    let summary: BudgetSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if summary.isPartial {
                Label("Planificación parcial", systemImage: "info.circle")
                    .font(.subheadline.bold()).foregroundStyle(.secondary)
                if summary.unplannedCount > 0 {
                    Text("Categorías sin planificar: \(summary.unplannedCount)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if summary.pendingDistributionCount > 0 {
                    Text("Categorías pendientes de distribuir: \(summary.pendingDistributionCount)")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Text("Saldo planificado").font(.subheadline).foregroundStyle(.secondary)
            Text(Money.text(summary.plannedBalance)).font(.title.bold())
            BudgetSummaryMetric(title: "Ingresos esperados", amount: summary.expectedIncome)
            BudgetSummaryMetric(title: "Gastos asignados", amount: summary.assignedExpense)
            if summary.plannedBalance < 0 && !summary.isPartial {
                Label("Los gastos asignados superan los ingresos esperados.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.orange)
            }
            Divider()
            Text("Movimientos registrados").font(.headline)
            BudgetSummaryMetric(title: "Ingresos cobrados", amount: summary.actualIncome)
            BudgetSummaryMetric(title: "Gastos reales", amount: summary.actualExpense)
            BudgetSummaryMetric(title: "Balance real", amount: summary.actualBalance)
            Text("Resumen en DOP. Los importes planificados no crean movimientos.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
    }
}

private struct BudgetSummaryMetric: View {
    let title: String
    let amount: Decimal

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                Text(title).foregroundStyle(.secondary)
                Spacer()
                Text(Money.text(amount)).fontWeight(.semibold)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title).foregroundStyle(.secondary)
                Text(Money.text(amount)).fontWeight(.semibold)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
