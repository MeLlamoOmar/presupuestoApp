import SwiftUI
import SwiftData

@main struct MyApp: App {
    private let store: FinanceStore

    init() {
        do {
            let container = try FinancePersistence.makeContainer()
            let legacyURL = try FinancePersistence.directory().appendingPathComponent("finanzas.json")
            let repository = FinanceRepository(container: container)
            store = FinanceStore(repository: repository, legacyURL: legacyURL)
        } catch {
            store = FinanceStore(unavailable:
                "No se pudieron abrir tus datos. Cierra y vuelve a abrir la app. Tus registros guardados no se han reemplazado.")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootTabView(store: store)
        }
    }
}
