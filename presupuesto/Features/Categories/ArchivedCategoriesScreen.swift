import SwiftUI

struct ArchivedCategoriesScreen: View {
    let store: FinanceStore
    @State private var editing: FinanceCategory?

    var body: some View {
        let archived = store.orderedCategories().filter(\.isArchived)
        List {
            if archived.isEmpty {
                ContentUnavailableView("Sin categorías archivadas", systemImage: "archivebox",
                    description: Text("Aquí podrás restaurar las categorías que dejes de utilizar."))
            }
            ForEach(archived) { category in
                Button { editing = category } label: {
                    CategoryAppearanceLabel(name: store.categoryTitle(category.id),
                                            appearance: store.appearance(for: category))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .navigationTitle("Archivadas")
        .sheet(item: $editing) { CategoryEditor(store: store, category: $0) }
    }
}

#Preview("Archivadas") {
    @Previewable @State var store = FinanceStore.preview()
    NavigationStack { ArchivedCategoriesScreen(store: store) }
}
