import SwiftUI

struct CategoryDeletionScreen: View {
    let store: FinanceStore
    let category: FinanceCategory
    let onComplete: () -> Void
    @State private var confirmsDeletion = false
    @State private var error: String?

    var body: some View {
        Form {
            if store.hasDeletionDependencies(category.id) {
                Text("Esta categoría tiene movimientos, presupuestos o subcategorías. Para conservar el historial, solo puedes archivarla.")
            } else {
                Button("Eliminar definitivamente", role: .destructive) { confirmsDeletion = true }
                    .disabled(store.loadError != nil)
            }
            if let error { Section { Text(error).foregroundStyle(.red) } }
        }
        .navigationTitle("Eliminar categoría")
        .confirmationDialog("¿Eliminar «\(category.name)»?",
                            isPresented: $confirmsDeletion, titleVisibility: .visible) {
            Button("Eliminar definitivamente", role: .destructive) {
                do {
                    try store.deleteCategory(id: category.id)
                    onComplete()
                } catch { self.error = error.localizedDescription }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("La categoría está vacía. Esta acción no se puede deshacer.")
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
