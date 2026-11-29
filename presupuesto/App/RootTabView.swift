import SwiftUI

struct RootTabView: View {
    let store: FinanceStore
    @State private var month = Date()
    @State private var showNew = false
    @State private var showCategories = false
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                DashboardScreen(store: store, month: $month, showBudgets: { selectedTab = 2 })
                    .navigationTitle("Mis finanzas")
                    .toolbar {
                        ToolbarItem(placement: .primaryAction) {
                            Button("Añadir", systemImage: "plus") { showNew = true }
                        }
                        ToolbarItem(placement: .secondaryAction) {
                            Button("Categorías", systemImage: "tag") { showCategories = true }
                        }
                    }
            }
            .tabItem { Label("Inicio", systemImage: "chart.pie.fill") }
            .tag(0)
            NavigationStack {
                MovementsScreen(store: store, month: $month)
                    .navigationTitle("Movimientos")
                    .toolbar {
                        Button("Añadir", systemImage: "plus") { showNew = true }
                    }
            }
            .tabItem { Label("Movimientos", systemImage: "arrow.up.arrow.down") }
            .tag(1)
            NavigationStack {
                BudgetsScreen(store: store, month: $month)
                    .navigationTitle("Presupuestos")
                    .toolbar {
                        Button("Categorías", systemImage: "tag") { showCategories = true }
                    }
            }
            .tabItem { Label("Presupuestos", systemImage: "chart.bar.fill") }
            .tag(2)
            NavigationStack {
                SettingsScreen(store: store)
            }
            .tabItem { Label("Ajustes", systemImage: "gearshape.fill") }
            .tag(3)
        }
        .tint(.teal)
        .environment(\.locale, Locale(identifier: "es_DO"))
        .environment(\.calendar, MonthCalendar.financial)
        .environment(\.timeZone, MonthCalendar.financial.timeZone)
        .sheet(isPresented: $showNew) { MovementEditor(store: store, initialDate: month) }
        .sheet(isPresented: $showCategories) { CategoriesScreen(store: store) }
        .safeAreaInset(edge: .top) {
            if let error = store.loadError {
                Text(error).font(.callout).padding().frame(maxWidth: .infinity)
                    .background(.red.opacity(0.15))
            }
        }
    }
}

#Preview {
    RootTabView(store: FinanceStore.preview())
}
