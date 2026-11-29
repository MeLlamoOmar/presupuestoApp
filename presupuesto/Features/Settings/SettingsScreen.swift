import SwiftUI

struct SettingsScreen: View {
    let store: FinanceStore
    @State private var rateText = ""
    @State private var loaded = false
    @FocusState private var isRateFocused: Bool
    @State private var saved = false
    @State private var error: String?

    private var rate: Decimal? { Money.parseExchangeRate(rateText) }

    var body: some View {
        Form {
            Section("Tasa guardada") {
                if let configured = store.data.usdToDOPRate {
                    Text("1 USD = \(Money.input(configured)) DOP").font(.headline)
                } else {
                    Text("Todavía no has configurado una tasa.").foregroundStyle(.secondary)
                }
                Text("Cada presupuesto conserva la tasa con la que se guardó.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Actualizar tasa") {
                Text("1 USD equivale a:")
                AmountField(title: "Pesos dominicanos por dólar", text: $rateText, decimalPlaces: 4)
                    .focused($isRateFocused)
                Text("Introduce una tasa mayor que cero, con hasta cuatro decimales.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("Guardar tasa") { save() }
                    .disabled(rate == nil || store.loadError != nil)
                if saved {
                    Label("Tasa guardada", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.teal)
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            Section {
                Text("La tasa se aplica al crear presupuestos en dólares. Cada presupuesto conserva la tasa con la que se guardó.")
                Text("Para actualizar uno existente, ábrelo y elige «Usar tasa de Ajustes». En el editor puedes elegir a qué meses se aplica el cambio.")
                Text("Los gastos y los resúmenes se registran en pesos dominicanos.")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .navigationTitle("Ajustes")
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            KeyboardDismissToolbar { isRateFocused = false }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let rate = store.data.usdToDOPRate { rateText = Money.input(rate) }
        }
        .onChange(of: rateText) {
            saved = false
            error = nil
        }
    }

    private func save() {
        guard let rate else { return }
        do {
            try store.setExchangeRate(rate)
            saved = true
            error = nil
        } catch {
            self.error = (error as? FinanceStoreError)?.errorDescription
                ?? "No se pudo guardar la tasa. Inténtalo de nuevo."
        }
    }
}

#Preview("Tasa de cambio") {
    @Previewable @State var store = BudgetPreviewData.makeStore()

    NavigationStack {
        SettingsScreen(store: store)
    }
    .tint(.teal)
    .environment(\.locale, Locale(identifier: "es_DO"))
}
