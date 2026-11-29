import SwiftUI

struct MovementsScreen: View {
    let store: FinanceStore
    @Binding var month: Date
    @State private var kind = "all"
    @State private var categoryID: UUID?
    @State private var editing: Movement?
    @State private var deleting: Movement?
    @State private var error: String?

    var body: some View {
        let index = CategoryIndex(store.data.categories)
        let ids = categoryID.map { Set([$0] + index.children(of: $0).map(\.id)) }
        let monthly = store.unsortedMovements(in: month)
        let filtered = monthly.filter { movement in
            (kind == "all" || movement.kind.rawValue == kind) &&
                (ids?.contains(movement.categoryID) ?? true)
        }.sorted(by: FinanceStore.movementOrder)
        List {
            Section { MonthPicker(month: $month) }
            Section {
                Picker("Tipo", selection: $kind) {
                    Text("Todos").tag("all")
                    Text("Gastos").tag(MovementKind.expense.rawValue)
                    Text("Ingresos").tag(MovementKind.income.rawValue)
                }
                Picker("Categoría", selection: $categoryID) {
                    Text("Todas").tag(nil as UUID?)
                    ForEach(index.roots.flatMap { [$0] + index.children(of: $0.id) }) { category in
                        Text(index.title(category.id)).tag(Optional(category.id))
                    }
                }
                if let categoryID, !index.children(of: categoryID).isEmpty {
                    Text("Incluye los movimientos de todas sus subcategorías.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Historial") {
                if filtered.isEmpty {
                    if monthly.isEmpty {
                        ContentUnavailableView("Sin movimientos", systemImage: "list.bullet.rectangle",
                            description: Text("Añade un ingreso o gasto para comenzar."))
                    } else {
                        ContentUnavailableView {
                            Label("Sin resultados", systemImage: "line.3.horizontal.decrease.circle")
                        } description: {
                            Text("Ningún movimiento coincide con estos filtros.")
                        } actions: {
                            Button("Limpiar filtros") { kind = "all"; categoryID = nil }
                        }
                    }
                }
                ForEach(filtered) { movement in
                    Button { editing = movement } label: {
                        MovementRow(movement: movement, category: index.byID[movement.categoryID],
                                    categoryTitle: index.title(movement.categoryID),
                                    appearance: index.byID[movement.categoryID].map { index.appearance(for: $0) })
                    }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button("Eliminar", role: .destructive) { deleting = movement }
                        Button("Editar") { editing = movement }.tint(.teal)
                    }
                    .contextMenu {
                        Button("Editar") { editing = movement }
                        Button("Eliminar", role: .destructive) { deleting = movement }
                    }
                }
            }
        }
        .onChange(of: store.data.categories.map(\.id)) {
            if let categoryID, store.category(categoryID) == nil { self.categoryID = nil }
        }
        .sheet(item: $editing) { MovementEditor(store: store, movement: $0, initialDate: month) }
        .confirmationDialog("¿Eliminar este movimiento?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), titleVisibility: .visible) {
            Button("Eliminar", role: .destructive) {
                guard let deleting else { return }
                do { try store.deleteMovement(id: deleting.id) }
                catch { self.error = "No se pudo eliminar. Inténtalo de nuevo." }
                self.deleting = nil
            }
        } message: {
            if let deleting {
                Text("\(Money.text(deleting.amount)) · \(store.categoryTitle(deleting.categoryID)) · \(deleting.date.formatted(date: .abbreviated, time: .omitted)). Esta acción no se puede deshacer. El presupuesto asignado se conserva.")
            }
        }
        .alert("No se pudo guardar", isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } }
        )) { Button("Aceptar") { error = nil } } message: { Text(error ?? "") }
    }
}

#Preview("Movimientos") {
    @Previewable @State var store = FinanceStore.preview()
    @Previewable @State var month = Date()

    NavigationStack {
        MovementsScreen(store: store, month: $month)
            .navigationTitle("Movimientos")
    }
    .tint(.teal)
    .environment(\.locale, Locale(identifier: "es_DO"))
}
