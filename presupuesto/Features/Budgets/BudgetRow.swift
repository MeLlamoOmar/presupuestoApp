import SwiftUI

struct BudgetRow: View {
    let category: FinanceCategory
    let actual: Decimal
    let planned: Decimal?
    let pendingDistribution: Bool
    var sourceAmount: Decimal? = nil
    var sourceCurrency = BudgetCurrency.dop
    var exchangeRate: Decimal? = nil
    var appearance: CategoryAppearance? = nil
    var isGroup = false
    var isPartial = false

    private var progress: Double {
        guard let planned, planned > 0 else { return actual > 0 ? 1 : 0 }
        return min(NSDecimalNumber(decimal: actual / planned).doubleValue, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CategoryAppearanceLabel(name: category.name,
                appearance: appearance ?? .init(symbol: category.symbol,
                    color: CategoryColor(rawValue: category.colorCode ?? "") ?? .teal))
                .font(.headline)
            if category.isArchived {
                Label("Archivada · Solo consulta", systemImage: "archivebox")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let planned {
                Text("Planificado: \(Money.text(planned))").font(.subheadline)
                Text("\(category.kind == .income ? "Recibido" : "Gastado"): \(Money.text(actual))")
                    .font(.subheadline)
                ProgressView(value: progress)
                    .tint(category.kind == .expense && actual > planned ? .orange : .teal)
                    .accessibilityLabel(category.kind == .income ? "Ingreso recibido" : "Consumo del presupuesto")
                if !isPartial {
                    BudgetDifference(kind: category.kind, actual: actual, planned: planned)
                }
            } else {
                Text("\(category.kind == .income ? "Recibido" : "Gastado"): \(Money.text(actual))")
                    .font(.subheadline).foregroundStyle(.secondary)
                if !pendingDistribution && !isGroup {
                    Text("Sin planificar · Toca para asignar importes")
                        .font(.caption).foregroundStyle(.teal)
                }
            }
            if pendingDistribution {
                Label("Pendiente de distribuir en quincenas", systemImage: "calendar.badge.exclamationmark")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

private struct BudgetDifference: View {
    let kind: MovementKind
    let actual: Decimal
    let planned: Decimal

    var body: some View {
        Group {
            if kind == .expense {
                if actual > planned {
                    Label("Excedido en \(Money.text(actual - planned))",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                } else {
                    Text("Disponible: \(Money.text(planned - actual))")
                        .foregroundStyle(.secondary)
                }
            } else if actual < planned {
                Text("Por recibir: \(Money.text(planned - actual))")
                    .foregroundStyle(.secondary)
            } else if actual > planned {
                Text("Recibido de más: \(Money.text(actual - planned))")
                    .foregroundStyle(.teal)
            } else {
                Label("Ingreso esperado recibido", systemImage: "checkmark.circle")
                    .foregroundStyle(.teal)
            }
        }
        .font(.caption)
    }
}
