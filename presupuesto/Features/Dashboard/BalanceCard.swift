import SwiftUI

struct BalanceCard: View {
    let income: Decimal
    let expense: Decimal

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Balance del mes").font(.subheadline).foregroundStyle(.secondary)
            Text(Money.text(income - expense)).font(.largeTitle.bold())
                .foregroundStyle(.primary)
            Divider()
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 24) {
                    SummaryAmount(title: "Ingresos", amount: income, symbol: "arrow.down.left", color: .teal)
                    Spacer()
                    SummaryAmount(title: "Gastos", amount: expense, symbol: "arrow.up.right", color: .orange)
                }
                VStack(alignment: .leading, spacing: 16) {
                    SummaryAmount(title: "Ingresos", amount: income, symbol: "arrow.down.left", color: .teal)
                    SummaryAmount(title: "Gastos", amount: expense, symbol: "arrow.up.right", color: .orange)
                }
            }
        }
        .padding(.vertical, 16)
    }
}

private struct SummaryAmount: View {
    let title: String
    let amount: Decimal
    let symbol: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol).font(.subheadline).foregroundStyle(color)
            Text(Money.text(amount)).font(.headline)
        }
    }
}
