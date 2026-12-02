import SwiftUI

struct RootTabView: View {
    let store: FinanceStore
    @State private var month = Date()
    @State private var showNew = false
    @State private var showCategories = false
    @State private var path: [Destination] = []

    private enum Destination: Hashable {
        case movements, budgets, settings
    }

    var body: some View {
        NavigationStack(path: $path) {
            DashboardScreen(store: store, month: $month,
                showBudgets: { path.append(.budgets) },
                showMovements: { path.append(.movements) },
                addMovement: { showNew = true })
                .toolbar {
                    ToolbarItem(placement: .navigation) {
                        Button("Ajustes", systemImage: "gearshape") { path.append(.settings) }
                            .labelStyle(.iconOnly)
                            .buttonBorderShape(.circle)
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button("Categorías", systemImage: "tag") { showCategories = true }
                            .labelStyle(.iconOnly)
                            .buttonBorderShape(.circle)
                    }
                }
                .navigationDestination(for: Destination.self) { destination in
                    switch destination {
                    case .movements:
                        MovementsScreen(store: store, month: $month)
                            .navigationTitle("Movimientos")
                            #if os(iOS)
                            .navigationBarTitleDisplayMode(.large)
                            #endif
                            .toolbar {
                                Button("Añadir", systemImage: "plus") { showNew = true }
                            }
                    case .budgets:
                        BudgetsScreen(store: store, month: $month)
                            .navigationTitle("Presupuestos")
                            #if os(iOS)
                            .navigationBarTitleDisplayMode(.large)
                            #endif
                            .toolbar {
                                Button("Categorías", systemImage: "tag") { showCategories = true }
                            }
                    case .settings:
                        SettingsScreen(store: store)
                            #if os(iOS)
                            .navigationBarTitleDisplayMode(.large)
                            #endif
                    }
                }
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
