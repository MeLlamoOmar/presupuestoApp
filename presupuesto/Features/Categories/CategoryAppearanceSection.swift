import SwiftUI

struct CategoryAppearanceSection: View {
    let name: String
    let parentAppearance: CategoryAppearance?
    @Binding var customizesAppearance: Bool
    @Binding var appearance: CategoryAppearance

    var body: some View {
        Section("Apariencia") {
            let displayed = customizesAppearance ? appearance : (parentAppearance ?? appearance)
            CategoryAppearanceLabel(name: name.isEmpty ? "Tu categoría" : name, appearance: displayed)
                .font(.headline).padding(.vertical, 8)
            if parentAppearance != nil {
                Toggle("Personalizar apariencia", isOn: $customizesAppearance)
                if !customizesAppearance {
                    Text("Usa el icono y color de la categoría principal y seguirá sus cambios.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            if parentAppearance == nil || customizesAppearance {
                NavigationLink {
                    CategoryIconPicker(symbol: $appearance.symbol, color: appearance.color)
                } label: {
                    HStack {
                        Text("Icono")
                        Spacer()
                        CategoryIcon(appearance: appearance)
                    }
                }
                Text("Color").font(.subheadline)
                CategoryColorPicker(selection: $appearance.color)
            }
        }
    }
}

#Preview("Apariencia clara") {
    @Previewable @State var appearance = CategoryAppearance(symbol: "house.fill", color: .blue)
    @Previewable @State var customizes = true
    NavigationStack {
        Form { CategoryAppearanceSection(name: "Hogar", parentAppearance: nil,
            customizesAppearance: $customizes, appearance: $appearance) }
    }
    .preferredColorScheme(.light)
}

#Preview("Apariencia oscura") {
    @Previewable @State var appearance = CategoryAppearance(symbol: "lightbulb.fill", color: .yellow)
    @Previewable @State var customizes = true
    NavigationStack {
        Form { CategoryAppearanceSection(name: "Electricidad",
            parentAppearance: .init(symbol: "house.fill", color: .purple),
            customizesAppearance: $customizes, appearance: $appearance) }
    }
    .preferredColorScheme(.dark)
}
