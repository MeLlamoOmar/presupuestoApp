import SwiftUI

struct CategoryEditor: View {
    let store: FinanceStore
    var category: FinanceCategory?
    var initialParentID: UUID? = nil
    var initialKind = MovementKind.expense
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var kind = MovementKind.expense
    @State private var parentID: UUID?
    @State private var preferredCurrency = BudgetCurrency.dop
    @State private var error: String?
    @State private var loaded = false
    @State private var appearance = CategoryAppearance()
    @State private var transferHistory = false
    @State private var customizesAppearance = true
    @FocusState private var isNameFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("Categoría") {
                    TextField("Nombre", text: $name)
                        .focused($isNameFocused)
                        .submitLabel(.done)
                        .onSubmit { isNameFocused = false }
                    if category == nil {
                        Picker("Tipo", selection: $kind) {
                            ForEach(MovementKind.allCases) { Text($0.title).tag($0) }
                        }
                        Picker("Categoría principal", selection: Binding(
                            get: { parentID }, set: { chooseParent($0) }
                        )) {
                            Text("Ninguna · categoría principal").tag(nil as UUID?)
                            ForEach(store.rootCategories(kind: kind).filter { !$0.isArchived }) {
                                Text($0.name).tag(Optional($0.id))
                            }
                        }
                    } else if let parentID, let parent = store.category(parentID) {
                        Text("Categoría principal: \(parent.name)")
                    } else {
                        Text("Categoría principal").foregroundStyle(.secondary)
                    }
                }
                CategoryAppearanceSection(name: name,
                    parentAppearance: parentID.flatMap { store.category($0) }.map { store.appearance(for: $0) },
                    customizesAppearance: $customizesAppearance, appearance: $appearance)
                Section("Moneda preferida") {
                    Picker("Moneda", selection: $preferredCurrency) {
                        ForEach(BudgetCurrency.allCases) { Text($0.title).tag($0) }
                    }
                    Text("Se seleccionará al crear un presupuesto. Podrás cambiarla en ese presupuesto. Los presupuestos existentes conservarán su moneda y tasa.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if category == nil, let parentID,
                   store.hasDirectHistory(parentID) {
                    Section {
                        Toggle("Autorizar traslado a General", isOn: $transferHistory)
                        Label("El historial y los presupuestos existentes pasarán a una subcategoría «General». La categoría principal mostrará la suma del grupo.", systemImage: "info.circle")
                            .font(.callout)
                    }
                }
                if let category, let current = store.category(category.id) {
                    CategoryActionsSection(store: store, category: current, onComplete: { dismiss() })
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle(category == nil
                ? (parentID == nil ? "Nueva categoría" : "Nueva subcategoría")
                : "Editar categoría")
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                KeyboardDismissToolbar { isNameFocused = false }
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                                  store.loadError != nil)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                kind = initialKind
                if let category {
                    name = category.name
                    kind = category.kind
                    parentID = category.parentID
                    preferredCurrency = category.preferredCurrency
                    appearance = store.appearance(for: category)
                    customizesAppearance = category.inheritsAppearance != true
                } else if let initialParentID, let parent = store.category(initialParentID) {
                    kind = parent.kind
                    parentID = parent.id
                    preferredCurrency = parent.preferredCurrency
                    appearance = store.appearance(for: parent)
                    customizesAppearance = false
                }
            }
            .onChange(of: kind) {
                if let parentID, store.category(parentID)?.kind != kind { chooseParent(nil) }
            }
        }
    }

    private func chooseParent(_ id: UUID?) {
        transferHistory = false
        parentID = id
        preferredCurrency = id.flatMap { store.category($0)?.preferredCurrency } ?? .dop
        if let parent = id.flatMap({ store.category($0) }) {
            if !customizesAppearance || category == nil {
                appearance = store.appearance(for: parent)
                customizesAppearance = false
            }
        } else {
            customizesAppearance = true
        }
    }

    private func save() {
        do {
            if let category {
                try store.updateCategory(id: category.id, name: name, preferredCurrency: preferredCurrency,
                                         appearance: appearance, inheritsAppearance: !customizesAppearance)
            } else {
                try store.createCategory(name: name, kind: kind, parentID: parentID,
                                         preferredCurrency: preferredCurrency,
                                         appearance: appearance, inheritsAppearance: !customizesAppearance,
                                         transferHistoryToGeneral: transferHistory)
            }
            dismiss()
        } catch {
            self.error = (error as? FinanceStoreError)?.errorDescription
                ?? "No se pudo guardar la categoría. Inténtalo de nuevo."
        }
    }
}

#Preview("Nueva subcategoría") {
    @Previewable @State var store = BudgetPreviewData.makeStore()

    CategoryEditor(store: store,
                   initialParentID: store.rootCategories(kind: .expense).first(where: { $0.name == "Suscripciones" })?.id)
        .tint(.teal)
        .environment(\.locale, Locale(identifier: "es_DO"))
}
