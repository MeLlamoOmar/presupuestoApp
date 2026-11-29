import SwiftUI

extension CategoryColor {
    func color(in scheme: ColorScheme) -> Color {
        switch self {
        case .teal: scheme == .dark ? .teal : Color(red: 0, green: 0.43, blue: 0.44)
        case .mint: scheme == .dark ? .mint : Color(red: 0.12, green: 0.45, blue: 0.33)
        case .green: scheme == .dark ? .green : Color(red: 0.18, green: 0.45, blue: 0.19)
        case .blue: .blue
        case .indigo: .indigo
        case .purple: .purple
        case .pink: .pink
        case .red: .red
        case .orange: scheme == .dark ? .orange : Color(red: 0.69, green: 0.32, blue: 0)
        case .yellow: scheme == .dark ? .yellow : Color(red: 0.54, green: 0.42, blue: 0)
        case .brown: scheme == .dark ? Color(red: 0.78, green: 0.59, blue: 0.43) : .brown
        case .gray: .gray
        }
    }
}

struct CategoryIcon: View {
    let appearance: CategoryAppearance
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .body) private var size = 36

    var body: some View {
        let color = appearance.color.color(in: colorScheme)
        Image(systemName: appearance.symbol)
            .font(.title3)
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            .accessibilityHidden(true)
    }
}

struct CategoryAppearanceLabel: View {
    let name: String
    let appearance: CategoryAppearance

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(appearance: appearance)
            Text(name).foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
