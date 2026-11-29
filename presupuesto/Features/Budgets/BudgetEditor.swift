import SwiftUI

struct BudgetEditor: View {
    let store: FinanceStore
    let category: FinanceCategory
    let month: Date
    @Environment(\.dismiss) private var dismiss
    @State private var firstAmount = ""
    @State private var secondAmount = ""
    @State private var currency = BudgetCurrency.dop
    @State private var savedRate: Decimal?
    @State private var error: String?
    @State private var loaded = false
    @State private var scope = BudgetUpdateScope.untilNextRule
    @State private var confirmsReplacement = false
    @State private var pendingCurrency: BudgetCurrency?
    private enum Field: Hashable { case firstAmount, secondAmount }
    @FocusState private var focusedField: Field?

    private var firstValue: Decimal? { Money.parse(firstAmount, allowsZero: true) }
    private var secondValue: Decimal? { Money.parse(secondAmount, allowsZero: true) }
    private var appliedRate: Decimal? { savedRate ?? store.data.usdToDOPRate }
    private var hasRate: Bool {
        currency == .dop || appliedRate.flatMap { Money.parseExchangeRate(Money.input($0)) } != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(category.name) {
                    Text(store.categoryTitle(category.id)).font(.headline)
                    Text(category.kind == .income ? "Ingresos esperados" : "Gastos asignados")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text(month, format: .dateTime.month(.wide).year())
                    Picker("Moneda del presupuesto", selection: Binding(
                        get: { currency }, set: { changeCurrency($0) }
                    )) {
                        ForEach(BudgetCurrency.allCases) { Text($0.title).tag($0) }
                    }
                }
                if currency == .usd {
                    BudgetExchangeRateSection(store: store, appliedRate: appliedRate) {
                        savedRate = store.data.usdToDOPRate
                    }
                }
                if let previous = store.budget(for: category.id, month: month),
                   !previous.isDistributed {
                    Section("Pendiente de distribuir") {
                        Text("Total mensual anterior: \(Money.text(previous.limit))")
                        Text("Asigna los importes de ambas quincenas. El nuevo total será su suma.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section("1.ª quincena · días 1–15") {
                    AmountField(title: "Importe en \(currency.rawValue)", text: $firstAmount, allowsZero: true)
                        .focused($focusedField, equals: .firstAmount)
                        .accessibilityLabel("Importe primera quincena en \(currency.rawValue)")
                    if currency == .usd, let firstValue, let appliedRate {
                        Text("Equivale a \(Money.text(Money.convertToDOP(firstValue, rate: appliedRate)))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section("2.ª quincena · día 16 a fin de mes") {
                    AmountField(title: "Importe en \(currency.rawValue)", text: $secondAmount, allowsZero: true)
                        .focused($focusedField, equals: .secondAmount)
                        .accessibilityLabel("Importe segunda quincena en \(currency.rawValue)")
                    if currency == .usd, let secondValue, let appliedRate {
                        Text("Equivale a \(Money.text(Money.convertToDOP(secondValue, rate: appliedRate)))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section("Total mensual") {
                    if let firstValue, let secondValue {
                        Text(Money.text(firstValue + secondValue, currency: currency)).font(.headline)
                        if currency == .usd, let appliedRate {
                            let totalDOP = Money.convertToDOP(firstValue, rate: appliedRate)
                                + Money.convertToDOP(secondValue, rate: appliedRate)
                            Text("Presupuesto en pesos: \(Money.text(totalDOP))")
                                .font(.subheadline)
                        }
                    } else {
                        Text("Completa ambas quincenas para calcular el total.")
                            .foregroundStyle(.secondary)
                    }
                    Text("Puedes asignar 0 a una quincena. Los movimientos se registran en DOP y no se crean al guardar.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Aplicar cambio") {
                    Picker("Alcance", selection: $scope) {
                        ForEach(BudgetUpdateScope.allCases, id: \.self) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    Text(scope.detail)
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .confirmationDialog("¿Cambiar de moneda?", isPresented: Binding(
                get: { pendingCurrency != nil },
                set: { if !$0 { pendingCurrency = nil } }
            ), titleVisibility: .visible) {
                Button("Cambiar y borrar importes", role: .destructive) {
                    if let pendingCurrency { applyCurrency(pendingCurrency) }
                    pendingCurrency = nil
                }
                Button("Cancelar", role: .cancel) { pendingCurrency = nil }
            } message: {
                Text("Tendrás que introducir de nuevo los importes de ambas quincenas.")
            }
            .confirmationDialog("¿Reemplazar la planificación guardada?", isPresented: $confirmsReplacement,
                                titleVisibility: .visible) {
                Button("Reemplazar planificación", role: .destructive) { save(confirmedReplacement: true) }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Se sustituirán las reglas guardadas de esta categoría desde el mes seleccionado. Los meses anteriores conservarán sus importes y tasas.")
            }
            .navigationTitle("Planificar quincenas")
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                KeyboardDismissToolbar { focusedField = nil }
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }
                        .disabled(firstValue == nil || secondValue == nil || !hasRate || store.loadError != nil)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let rule = store.budget(for: category.id, month: month) {
                    currency = rule.currency
                    savedRate = rule.exchangeRate
                    if rule.isDistributed,
                       let first = rule.firstHalfAmount, let second = rule.secondHalfAmount {
                        firstAmount = Money.input(first)
                        secondAmount = Money.input(second)
                    }
                } else {
                    currency = category.preferredCurrency
                    savedRate = currency == .usd ? store.data.usdToDOPRate : nil
                }
            }
        }
    }

    private func changeCurrency(_ value: BudgetCurrency) {
        guard value != currency else { return }
        if !firstAmount.isEmpty || !secondAmount.isEmpty {
            pendingCurrency = value
        } else {
            applyCurrency(value)
        }
    }

    private func applyCurrency(_ value: BudgetCurrency) {
        currency = value
        // Re-enter amounts so a number in pesos isn't silently reinterpreted as dollars.
        firstAmount = ""
        secondAmount = ""
        savedRate = value == .usd ? store.data.usdToDOPRate : nil
        error = nil
    }

    private func save(confirmedReplacement: Bool = false) {
        guard let firstValue, let secondValue else { return }
        do {
            try store.setBudget(categoryID: category.id, month: month,
                                firstHalfAmount: firstValue, secondHalfAmount: secondValue,
                                currency: currency, exchangeRate: currency == .usd ? appliedRate : nil,
                                scope: scope, confirmedReplacement: confirmedReplacement)
            dismiss()
        } catch FinanceStoreError.budgetReplacementRequiresConfirmation {
            confirmsReplacement = true
        } catch {
            self.error = (error as? FinanceStoreError)?.errorDescription
                ?? "No se pudo guardar la planificación. Inténtalo de nuevo."
        }
    }
}

private extension BudgetUpdateScope {
    var title: LocalizedStringKey {
        switch self {
        case .currentMonthOnly: "Solo este mes"
        case .untilNextRule: "Hasta la próxima regla"
        case .replaceFutureRules: "Reemplazar reglas futuras"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .currentMonthOnly: "Los demás meses mantienen su planificación."
        case .untilNextRule: "Se aplica desde este mes hasta la próxima regla guardada. Si no hay otra, se repite cada mes."
        case .replaceFutureRules: "Se aplica desde este mes y sustituye la planificación guardada desde esa fecha."
        }
    }
}

private struct BudgetExchangeRateSection: View {
    let store: FinanceStore
    let appliedRate: Decimal?
    let useCurrentRate: () -> Void

    var body: some View {
        Section("Conversión a pesos") {
            if let appliedRate {
                Text("Tasa aplicada: 1 USD = \(Money.input(appliedRate)) DOP")
                Text("Esta tasa quedará guardada con el presupuesto.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("Configura una tasa en Ajustes para convertir y guardar este presupuesto.")
                    .foregroundStyle(.secondary)
            }
            if let current = store.data.usdToDOPRate, current != appliedRate {
                Text("Tasa de Ajustes: 1 USD = \(Money.input(current)) DOP")
                    .font(.footnote)
                Button("Usar tasa de Ajustes", action: useCurrentRate)
            }
            NavigationLink("Configurar tasa en Ajustes") {
                SettingsScreen(store: store)
            }
        }
    }
}

#Preview("Reparto desigual") {
    @Previewable @State var store = BudgetPreviewData.makeStore()

    if let category = store.data.categories.first(where: { $0.name == "Alimentación" }) {
        BudgetEditor(store: store, category: category, month: Date())
            .tint(.teal)
            .environment(\.locale, Locale(identifier: "es_DO"))
    }
}

#Preview("Pendiente de distribuir") {
    @Previewable @State var store = BudgetPreviewData.makeStore()

    if let category = store.data.categories.first(where: { $0.name == "Hogar" }) {
        BudgetEditor(store: store, category: category, month: Date())
            .tint(.teal)
            .environment(\.locale, Locale(identifier: "es_DO"))
    }
}

#Preview("Presupuesto en dólares") {
    @Previewable @State var store = BudgetPreviewData.makeStore()

    if let category = store.data.categories.first(where: { $0.name == "Ocio" }) {
        BudgetEditor(store: store, category: category, month: Date())
            .tint(.teal)
            .environment(\.locale, Locale(identifier: "es_DO"))
    }
}
