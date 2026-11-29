import SwiftUI

struct CategoryDeletionScreen: View {
    let store: FinanceStore
    let category: FinanceCategory
    let onComplete: () -> Void
    @State private var destinationID: UUID?
    @State private var confirmsDeletion = false
    @State private var error: String?

    var body: some View {
        let ids = store.categoryIDs(including: category.id)
        let movements = store.data.movements.filter { ids.contains($0.categoryID) }
        let budgets = store.data.budgets.filter { ids.contains($0.categoryID) }
        let destinations = store.deletionDestinations(for: category.id)
        Form {
            Section("Categorías que se eliminarán") {
                ForEach(store.affectedCategories(category.id)) { item in
                    Text(store.categoryTitle(item.id))
                }
            }
            Section("Datos afectados") {
                Text("Movimientos a trasladar: \(movements.count)")
                Text("Reglas de presupuesto a eliminar: \(budgets.count)")
                Text("Los presupuestos asociados se eliminarán también de los meses anteriores. No se sumarán al destino. Esta acción no se puede deshacer.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if !movements.isEmpty {
                Section("Conservar movimientos") {
                    if destinations.isEmpty {
                        Text("Crea una categoría activa del mismo tipo para recibir los movimientos.")
                    } else {
                        Picker("Trasladar a", selection: $destinationID) {
                            Text("Selecciona un destino").tag(nil as UUID?)
                            ForEach(destinations) { item in
                                Text(store.categoryTitle(item.id)).tag(Optional(item.id))
                            }
                        }
                    }
                    NavigationLink("Crear categoría de destino") {
                        CategoryEditor(store: store, initialKind: category.kind)
                    }
                    Text("Todos los movimientos del grupo conservarán sus importes, fechas y notas en el destino elegido.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section {
                Button("Eliminar definitivamente", role: .destructive) { confirmsDeletion = true }
                    .disabled(store.loadError != nil || (!movements.isEmpty &&
                        !destinations.contains(where: { $0.id == destinationID })))
            }
            if let error { Section { Text(error).foregroundStyle(.red) } }
        }
        .navigationTitle("Eliminar categoría")
        .confirmationDialog("¿Eliminar «\(category.name)» y sus subcategorías?",
                            isPresented: $confirmsDeletion, titleVisibility: .visible) {
            Button("Eliminar definitivamente", role: .destructive) {
                do {
                    try store.deleteCategory(id: category.id, destinationID: destinationID)
                    onComplete()
                } catch { self.error = error.localizedDescription }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            let destination = destinationID.map { store.categoryTitle($0) } ?? "Sin traslado"
            Text("\(ids.count) categorías y \(budgets.count) reglas de presupuesto se eliminarán. \(movements.count) movimientos se trasladarán a: \(destination).")
        }
    }
}

#Preview("Eliminar grupo") {
    @Previewable @State var store = BudgetPreviewData.makeStore()
    NavigationStack {
        if let category = store.rootCategories(kind: .expense).first {
            CategoryDeletionScreen(store: store, category: category, onComplete: {})
        }
    }
}
