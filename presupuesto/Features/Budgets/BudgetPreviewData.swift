import Foundation

@MainActor
enum BudgetPreviewData {
    static func makeStore() -> FinanceStore {
        do {
            let repository = FinanceRepository(container:
                try FinancePersistence.makeContainer(inMemory: true))
            var data = try repository.load()
            guard let food = data.categories.first(where: { $0.name == "Alimentación" }),
                  let transport = data.categories.first(where: { $0.name == "Transporte" }),
                  let leisure = data.categories.first(where: { $0.name == "Ocio" }),
                  let home = data.categories.first(where: { $0.name == "Hogar" }),
                  let salary = data.categories.first(where: { $0.kind == .income }) else {
                return FinanceStore(unavailable: "No se pudieron preparar las categorías de ejemplo.")
            }
            let month = MonthCalendar.startOfMonth(Date())
            guard let firstDate = MonthCalendar.financial.date(byAdding: .day, value: 4, to: month),
                  let secondDate = MonthCalendar.financial.date(byAdding: .day, value: 19, to: month) else {
                return FinanceStore(unavailable: "No se pudieron preparar las fechas de ejemplo.")
            }
            let subscriptions = FinanceCategory(name: "Suscripciones", kind: .expense, symbol: "play.rectangle",
                                                preferredCurrencyCode: "USD")
            let netflix = FinanceCategory(name: "Netflix", kind: .expense, symbol: "tv",
                                          parentID: subscriptions.id, preferredCurrencyCode: "USD")
            let spotify = FinanceCategory(name: "Spotify", kind: .expense, symbol: "music.note",
                                          parentID: subscriptions.id, preferredCurrencyCode: "USD")
            data.categories.append(contentsOf: [subscriptions, netflix, spotify])
            data.budgets = [
                .init(categoryID: netflix.id, month: month, limit: 1200,
                      firstHalfAmount: 20, secondHalfAmount: 0, currencyCode: "USD", exchangeRate: 60),
                .init(categoryID: spotify.id, month: month, limit: 600,
                      firstHalfAmount: 0, secondHalfAmount: 10, currencyCode: "USD", exchangeRate: 60),
                .init(categoryID: leisure.id, month: month, limit: 3000,
                      firstHalfAmount: 20, secondHalfAmount: 30,
                      currencyCode: "USD", exchangeRate: 60),
                .init(categoryID: food.id, month: month, limit: 10000,
                      firstHalfAmount: 6000, secondHalfAmount: 4000),
                .init(categoryID: transport.id, month: month, limit: 3000,
                      firstHalfAmount: 1500, secondHalfAmount: 1500),
                .init(categoryID: home.id, month: month, limit: 10000),
                .init(categoryID: salary.id, month: month, limit: 30000,
                      firstHalfAmount: 15000, secondHalfAmount: 15000)
            ]
            data.movements = [
                .init(kind: .expense, amount: 1230, date: firstDate, categoryID: netflix.id, note: "Cargo en pesos"),
                .init(kind: .income, amount: 12500, date: firstDate,
                      categoryID: salary.id, note: "Nómina"),
                .init(kind: .expense, amount: 8000, date: firstDate,
                      categoryID: food.id, note: "Compra del supermercado"),
                .init(kind: .expense, amount: 3000, date: secondDate,
                      categoryID: food.id, note: "Compra de la segunda quincena"),
                .init(kind: .expense, amount: 900, date: firstDate,
                      categoryID: transport.id, note: "Transporte")
            ]
            data.usdToDOPRate = 60
            try repository.replaceSnapshot(data)
            return FinanceStore(repository: repository)
        } catch {
            return FinanceStore(unavailable: "No se pudo preparar la planificación de ejemplo.")
        }
    }
}
