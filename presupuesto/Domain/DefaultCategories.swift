import Foundation

nonisolated enum DefaultCategories {
    static func make() -> [FinanceCategory] {
        [
            .init(name: "Alimentación", kind: .expense, symbol: "fork.knife"),
            .init(name: "Transporte", kind: .expense, symbol: "bus.fill"),
            .init(name: "Hogar", kind: .expense, symbol: "house.fill"),
            .init(name: "Ocio", kind: .expense, symbol: "popcorn.fill"),
            .init(name: "Salud", kind: .expense, symbol: "heart.fill"),
            .init(name: "Otros gastos", kind: .expense, symbol: "ellipsis.circle.fill"),
            .init(name: "Salario", kind: .income, symbol: "briefcase.fill"),
            .init(name: "Otros ingresos", kind: .income, symbol: "plus.circle.fill")
        ]
    }
}
