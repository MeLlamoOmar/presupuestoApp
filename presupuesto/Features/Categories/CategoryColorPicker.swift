import SwiftUI

struct CategoryColorPicker: View {
    @Binding var selection: CategoryColor
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .body) private var cellWidth = 76

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: cellWidth))], spacing: 12) {
            ForEach(CategoryColor.allCases) { color in
                Button { selection = color } label: {
                    VStack(spacing: 6) {
                        Circle()
                            .fill(color.color(in: colorScheme))
                            .frame(width: 36, height: 36)
                            .overlay {
                                if selection == color {
                                    Image(systemName: "checkmark").font(.body.bold())
                                        .foregroundStyle(colorScheme == .dark ? .black : .white)
                                }
                            }
                        Text(color.title).font(.caption).foregroundStyle(.primary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(color.title)
                .accessibilityAddTraits(selection == color ? .isSelected : [])
            }
        }
        .padding(.vertical, 8)
    }
}
