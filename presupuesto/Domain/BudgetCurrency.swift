import Foundation

nonisolated enum BudgetCurrency: String, Codable, CaseIterable, Identifiable {
    case dop = "DOP"
    case usd = "USD"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dop: "Pesos (DOP)"
        case .usd: "Dólares (USD)"
        }
    }
}
