import Foundation

nonisolated enum CategoryColor: String, CaseIterable, Codable, Identifiable {
    case teal, mint, green, blue, indigo, purple, pink, red, orange, yellow, brown, gray

    var id: String { rawValue }

    var title: String {
        switch self {
        case .teal: "Turquesa"
        case .mint: "Menta"
        case .green: "Verde"
        case .blue: "Azul"
        case .indigo: "Índigo"
        case .purple: "Morado"
        case .pink: "Rosa"
        case .red: "Rojo"
        case .orange: "Naranja"
        case .yellow: "Amarillo"
        case .brown: "Marrón"
        case .gray: "Gris"
        }
    }
}

nonisolated struct CategoryAppearance: Equatable {
    var symbol = "tag.fill"
    var color = CategoryColor.teal
}
