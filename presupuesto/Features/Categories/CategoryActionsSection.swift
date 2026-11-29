import SwiftUI

struct CategoryActionsSection: View {
    let store: FinanceStore
    let category: FinanceCategory
    let onComplete: () -> Void
    @State private var confirmsArchive = false
    @State private var confirmsRestore = false
    @State private var error: String?

    var body: some View {
        Section("Administrar categoría") {
            if category.isArchived {
                Label("Archivada", systemImage: "archivebox")
                Button("Restaurar categoría") { confirmsRestore = true }
            } else {
                Button("Archivar categoría", systemImage: "archivebox") { confirmsArchive = true }
            }
            if store.hasDeletionDependencies(category.id) {
                Text("El historial o las subcategorías impiden la eliminación definitiva.")
                    .font(.footnote)
            } else {
                NavigationLink {
                    CategoryDeletionScreen(store: store, category: category, onComplete: onComplete)
                } label: {
                    Label("Eliminar definitivamente", systemImage: "trash").foregroundStyle(.red)
                }
            }
            if let error { Text(error).foregroundStyle(.red) }
        }
        .disabled(store.loadError != nil)
        .confirmationDialog("¿Archivar «\(category.name)»?", isPresented: $confirmsArchive,
                            titleVisibility: .visible) {
            Button("Archivar") { perform { try store.archiveCategory(id: category.id) } }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Incluye sus subcategorías activas. Conserva todos los movimientos y presupuestos históricos y del mes actual. Los presupuestos dejarán de repetirse el próximo mes calendario.")
        }
        .confirmationDialog("¿Restaurar «\(category.name)»?", isPresented: $confirmsRestore,
                            titleVisibility: .visible) {
            Button("Restaurar") { perform { try store.restoreCategory(id: category.id) } }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text(category.parentID == nil
                ? "Restaurará las subcategorías archivadas junto con este grupo. No reactivará presupuestos cerrados; podrás planificar de nuevo."
                : "Si la categoría principal está archivada, también se restaurará. No reactivará presupuestos cerrados.")
        }
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
            onComplete()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
