import SwiftUI

struct CategoryIconPicker: View {
    @Binding var symbol: String
    let color: CategoryColor
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .body) private var cellWidth = 88

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                ForEach(CategoryIconCatalog.groups) { group in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(group.id).font(.headline)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: cellWidth))], spacing: 12) {
                            ForEach(group.icons) { icon in
                                Button {
                                    symbol = icon.id
                                    dismiss()
                                } label: {
                                    VStack(spacing: 6) {
                                        CategoryIcon(appearance: .init(symbol: icon.id, color: color))
                                        Text(icon.title).font(.caption).foregroundStyle(.primary)
                                            .multilineTextAlignment(.center)
                                        Image(systemName: "checkmark.circle.fill")
                                            .opacity(symbol == icon.id ? 1 : 0)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 100, alignment: .top)
                                    .padding(6)
                                    .background(.quaternary.opacity(symbol == icon.id ? 1 : 0),
                                                in: RoundedRectangle(cornerRadius: 12))
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(icon.title)
                                .accessibilityAddTraits(symbol == icon.id ? .isSelected : [])
                            }
                        }
                    }
                }
            }
            .padding()
        }
        .navigationTitle("Elegir icono")
    }
}

#Preview("Iconos") {
    @Previewable @State var symbol = "house.fill"
    NavigationStack { CategoryIconPicker(symbol: $symbol, color: .teal) }
}
