import SwiftUI

struct MovementEditor: View {
    let store: FinanceStore
    var movement: Movement?
    let initialDate: Date
    @Environment(\.dismiss) private var dismiss
    @State private var kind = MovementKind.expense
    @State private var amount = ""
    @State private var date = Date()
    @State private var categoryID: UUID?
    @State private var note = ""
    @State private var error: String?
    @State private var loaded = false
    @State private var confirmsDeletion = false
    private enum Field: Hashable { case amount, note }
    @FocusState private var focusedField: Field?

    private var categories: [FinanceCategory] {
        var result = store.selectableCategories(kind: kind)
        if let movement, let original = store.category(movement.categoryID),
           original.kind == kind, original.isArchived {
            result.append(original)
        }
        return result
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Movimiento") {
                    Picker("Tipo", selection: $kind) {
                        ForEach(MovementKind.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    AmountField(title: "Importe en DOP", text: $amount)
                        .focused($focusedField, equals: .amount)
                    DatePicker("Fecha", selection: $date, displayedComponents: .date)
                    Picker("Categoría", selection: $categoryID) {
                        Text("Selecciona una categoría").tag(nil as UUID?)
                        ForEach(categories) { item in
                            Text(store.categoryTitle(item.id) + (item.isArchived ? " · Archivada" : ""))
                                .tag(Optional(item.id))
                        }
                    }
                    if let categoryID, store.category(categoryID)?.parentID != nil {
                        Text(store.categoryTitle(categoryID))
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    TextField("Nota (opcional)", text: $note, axis: .vertical)
                        .focused($focusedField, equals: .note)
                }
                if movement != nil {
                    Section {
                        Button("Eliminar movimiento", role: .destructive) { confirmsDeletion = true }
                            .disabled(store.loadError != nil)
                    }
                }
                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }
            }
            .navigationTitle(movement == nil ? "Nuevo movimiento" : "Editar movimiento")
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                KeyboardDismissToolbar { focusedField = nil }
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }
                        .disabled(Money.parse(amount) == nil || categoryID == nil || store.loadError != nil)
                }
            }
            .confirmationDialog("¿Eliminar este movimiento?", isPresented: $confirmsDeletion,
                                titleVisibility: .visible) {
                Button("Eliminar", role: .destructive) {
                    guard let movement else { return }
                    do {
                        try store.deleteMovement(id: movement.id)
                        dismiss()
                    } catch { self.error = error.localizedDescription }
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                if let movement {
                    Text("\(Money.text(movement.amount)) · \(store.categoryTitle(movement.categoryID)) · \(movement.date.formatted(date: .abbreviated, time: .omitted)). Se eliminará el registro guardado. El presupuesto asignado se conserva.")
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let movement {
                    kind = movement.kind
                    amount = Money.input(movement.amount)
                    date = movement.date
                    categoryID = movement.categoryID
                    note = movement.note
                } else {
                    date = MonthCalendar.contains(initialDate, in: Date())
                        ? Date() : MonthCalendar.startOfMonth(initialDate)
                    categoryID = categories.first?.id
                }
            }
            .onChange(of: kind) {
                if !categories.contains(where: { $0.id == categoryID }) {
                    categoryID = categories.first?.id
                }
            }
        }
    }

    private func save() {
        guard let value = Money.parse(amount), let categoryID,
              categories.contains(where: { $0.id == categoryID }) else {
            error = "Introduce un importe mayor que cero, con hasta dos decimales, y elige una categoría."
            return
        }
        let record = Movement(id: movement?.id ?? UUID(), kind: kind, amount: value,
                              date: date, categoryID: categoryID,
                              note: note.trimmingCharacters(in: .whitespacesAndNewlines))
        do {
            try store.saveMovement(record)
            dismiss()
        } catch { self.error = (error as? FinanceStoreError)?.errorDescription
            ?? "No se pudo guardar el movimiento. Inténtalo de nuevo." }
    }
}

#Preview("Gasto en subcategoría") {
    @Previewable @State var store = BudgetPreviewData.makeStore()

    if let movement = store.data.movements.first(where: { store.category($0.categoryID)?.parentID != nil }) {
        MovementEditor(store: store, movement: movement, initialDate: Date())
            .tint(.teal)
            .environment(\.locale, Locale(identifier: "es_DO"))
    }
}

#Preview("Nuevo movimiento") {
    @Previewable @State var store = FinanceStore.preview()

    MovementEditor(store: store, initialDate: Date())
        .tint(.teal)
        .environment(\.locale, Locale(identifier: "es_DO"))
}
