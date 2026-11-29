import SwiftUI

struct CategoriesScreen: View {
    let store: FinanceStore
    @Environment(\.dismiss) private var dismiss
    @State private var editor: CategoryEditorRequest?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Organiza tus categorías con un nivel de subcategorías. La moneda preferida se usará al crear presupuestos; los movimientos siguen en DOP.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    NavigationLink {
                        ArchivedCategoriesScreen(store: store)
                    } label: {
                        Label("Categorías archivadas", systemImage: "archivebox")
                    }
                }
                ForEach(MovementKind.allCases) { kind in
                    Section(kind == .expense ? "Gastos" : "Ingresos") {
                        let roots = store.rootCategories(kind: kind).filter { !$0.isArchived }
                        ForEach(roots) { category in
                            CategoryGroupRow(store: store, category: category, children: store.children(of: category.id).filter { !$0.isArchived },
                                edit: { editor = CategoryEditorRequest(category: $0) },
                                addChild: { editor = CategoryEditorRequest(parentID: category.id) })
                        }
                    }
                }
            }
            .navigationTitle("Categorías")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Listo") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Nueva categoría", systemImage: "plus") {
                        editor = CategoryEditorRequest()
                    }
                }
            }
            .sheet(item: $editor) { request in
                CategoryEditor(store: store, category: request.category, initialParentID: request.parentID)
            }
        }
    }
}

private struct CategoryEditorRequest: Identifiable {
    let id = UUID()
    var category: FinanceCategory? = nil
    var parentID: UUID? = nil
}

private struct CategoryGroupRow: View {
    let store: FinanceStore
    let category: FinanceCategory
    let children: [FinanceCategory]
    let edit: (FinanceCategory) -> Void
    let addChild: () -> Void

    var body: some View {
        DisclosureGroup {
            Button("Editar categoría", systemImage: "pencil") { edit(category) }
            ForEach(children) { child in
                Button { edit(child) } label: {
                    CategoryNameLabel(category: child, appearance: store.appearance(for: child))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
            }
            Button("Añadir subcategoría", systemImage: "plus.circle", action: addChild)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                CategoryNameLabel(category: category, appearance: store.appearance(for: category))
                Text("\(children.count) subcategorías activas")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.borderless)
        .padding(.vertical, 4)
    }
}

private struct CategoryNameLabel: View {
    let category: FinanceCategory
    let appearance: CategoryAppearance

    var body: some View {
        HStack {
            CategoryAppearanceLabel(name: category.name, appearance: appearance)
            Spacer()
            Text(category.preferredCurrency.rawValue)
                .font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("Categorías y subcategorías") {
    @Previewable @State var store = BudgetPreviewData.makeStore()

    CategoriesScreen(store: store)
        .tint(.teal)
        .environment(\.locale, Locale(identifier: "es_DO"))
}
