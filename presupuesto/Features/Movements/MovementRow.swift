import SwiftUI

struct MovementRow: View {
    let movement: Movement
    let category: FinanceCategory?
    var categoryTitle: String? = nil
    var appearance: CategoryAppearance? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            CategoryIcon(appearance: appearance ?? .init(symbol: category?.symbol ?? "tag.fill",
                color: CategoryColor(rawValue: category?.colorCode ?? "") ?? .teal))
            VStack(alignment: .leading, spacing: 5) {
                Text(category?.name ?? "Categoría").font(.headline)
                if category?.parentID != nil, let categoryTitle {
                    Text(categoryTitle).font(.caption).foregroundStyle(.secondary)
                }
                if !movement.note.isEmpty { Text(movement.note).font(.subheadline) }
                Text(movement.date, format: .dateTime.day().month(.abbreviated).year())
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Text("\(movement.kind == .income ? "+" : "−")\(Money.text(movement.amount))")
                .font(.subheadline.bold())
                .foregroundStyle(movement.kind == .income ? .teal : .primary)
                .accessibilityLabel("\(movement.kind.title): \(Money.text(movement.amount))")
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
