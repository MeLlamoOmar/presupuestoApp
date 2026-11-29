import Foundation
import Observation

enum FinanceStoreError: LocalizedError {
    case invalidAmount
    case invalidExchangeRate
    case missingExchangeRate
    case invalidBudgetAmount
    case invalidCategory
    case transferRequiresConsent
    case invalidParentCategory
    case categoryHasSubcategories
    case emptyCategoryName
    case duplicateCategoryName

    var errorDescription: String? {
        switch self {
        case .invalidAmount:
            "Introduce un importe mayor que cero, con hasta dos decimales."
        case .invalidExchangeRate:
            "Introduce una tasa mayor que cero, con hasta cuatro decimales y un máximo de 1,000,000 DOP por USD."
        case .missingExchangeRate:
            "Configura la tasa USD a DOP en Ajustes antes de guardar un presupuesto en dólares."
        case .invalidBudgetAmount:
            "Introduce un importe igual o mayor que cero, con hasta dos decimales, para cada quincena."
        case .invalidCategory:
            "Elige una categoría válida para este tipo de movimiento."
        case .transferRequiresConsent:
            "Confirma el traslado del historial a General antes de crear la subcategoría."
        case .invalidParentCategory:
            "Elige una categoría principal del mismo tipo. Solo se permite un nivel de subcategorías."
        case .categoryHasSubcategories:
            "Selecciona una subcategoría para asignar el movimiento o el presupuesto."
        case .emptyCategoryName:
            "Introduce un nombre para la categoría."
        case .duplicateCategoryName:
            "Ya existe una categoría con este nombre."
        }
    }
}

@MainActor @Observable
final class FinanceStore {
    private(set) var data = FinanceData()
    private(set) var loadError: String?
    @ObservationIgnored private let repository: FinanceRepository?

    init(repository: FinanceRepository, legacyURL: URL? = nil) {
        self.repository = repository
        do {
            data = try repository.load(legacyURL: legacyURL)
        } catch let error as FinancePersistenceError {
            loadError = error.localizedDescription
        } catch {
            loadError = "No se pudieron abrir o importar tus datos. Cierra y vuelve a abrir la app. Tus registros guardados no se han reemplazado."
        }
    }

    init(unavailable message: String) {
        repository = nil
        loadError = message
    }

    static func preview() -> FinanceStore {
        do {
            let repository = FinanceRepository(container:
                try FinancePersistence.makeContainer(inMemory: true))
            return FinanceStore(repository: repository)
        } catch {
            return FinanceStore(unavailable: "No se pudo preparar la vista previa.")
        }
    }

    func saveMovement(_ movement: Movement) throws {
        try validateAmount(movement.amount)
        guard let category = category(movement.categoryID), category.kind == movement.kind else {
            throw FinanceStoreError.invalidCategory
        }
        if category.isArchived {
            guard data.movements.contains(where: { $0.id == movement.id && $0.categoryID == category.id }) else {
                throw CategoryLifecycleError.archivedCategory
            }
        }
        guard children(of: category.id).isEmpty else { throw FinanceStoreError.categoryHasSubcategories }
        var record = movement
        record.note = record.note.trimmingCharacters(in: .whitespacesAndNewlines)
        try commit {
            if let index = $0.movements.firstIndex(where: { $0.id == record.id }) {
                $0.movements[index] = record
            } else {
                $0.movements.append(record)
            }
        }
    }

    func deleteMovement(id: UUID) throws {
        try commit { $0.movements.removeAll { $0.id == id } }
    }

    @discardableResult
    func createCategory(name: String, kind: MovementKind, parentID: UUID? = nil,
                        preferredCurrency: BudgetCurrency? = nil,
                        appearance: CategoryAppearance = CategoryAppearance(),
                        inheritsAppearance: Bool = true, transferHistoryToGeneral: Bool = false) throws -> FinanceCategory {
        let parent: FinanceCategory?
        if let parentID {
            guard let candidate = category(parentID), candidate.parentID == nil, !candidate.isArchived,
                  candidate.kind == kind else { throw FinanceStoreError.invalidParentCategory }
            parent = candidate
        } else {
            parent = nil
        }
        let clean = try validatedCategoryName(name, kind: kind, parentID: parentID)
        let currency = preferredCurrency ?? parent?.preferredCurrency ?? .dop
        let created = FinanceCategory(name: clean, kind: kind, symbol: appearance.symbol,
                                      parentID: parentID, preferredCurrencyCode: currency.rawValue,
                                      colorCode: appearance.color.rawValue,
                                      inheritsAppearance: parentID != nil && inheritsAppearance)
        let needsGeneral = parent.map { hasDirectHistory($0.id) } ?? false
        guard !needsGeneral || transferHistoryToGeneral else { throw FinanceStoreError.transferRequiresConsent }
        try commit {
            $0.categories.append(created)
            if let parent, needsGeneral {
                // Move existing direct records together so the parent becomes an aggregate.
                let general: FinanceCategory
                if clean.compare("General", options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame {
                    general = created
                } else if let existing = $0.categories.first(where: {
                    $0.parentID == parent.id &&
                    $0.name.compare("General", options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
                }) {
                    general = existing
                } else {
                    general = FinanceCategory(name: "General", kind: kind, symbol: parent.symbol,
                                              parentID: parent.id,
                                              preferredCurrencyCode: parent.preferredCurrency.rawValue,
                                              colorCode: parent.colorCode, inheritsAppearance: true)
                    $0.categories.append(general)
                }
                for index in $0.movements.indices where $0.movements[index].categoryID == parent.id {
                    $0.movements[index].categoryID = general.id
                }
                for index in $0.budgets.indices where $0.budgets[index].categoryID == parent.id {
                    $0.budgets[index].categoryID = general.id
                }
            }
        }
        return created
    }

    func updateCategory(id: UUID, name: String, preferredCurrency: BudgetCurrency,
                        appearance: CategoryAppearance? = nil, inheritsAppearance: Bool? = nil) throws {
        guard let existing = category(id),
              let index = data.categories.firstIndex(where: { $0.id == id }) else {
            throw FinanceStoreError.invalidCategory
        }
        let clean = try validatedCategoryName(name, kind: existing.kind,
                                             parentID: existing.parentID, excluding: id)
        try commit {
            if let appearance {
                $0.categories[index].symbol = appearance.symbol
                $0.categories[index].colorCode = appearance.color.rawValue
            }
            if let inheritsAppearance {
                $0.categories[index].inheritsAppearance = existing.parentID != nil && inheritsAppearance
            }
            $0.categories[index].name = clean
            $0.categories[index].preferredCurrencyCode = preferredCurrency.rawValue
        }
    }

    func renameCategory(id: UUID, name: String) throws {
        guard let category = category(id) else { throw FinanceStoreError.invalidCategory }
        try updateCategory(id: id, name: name, preferredCurrency: category.preferredCurrency)
    }

    func setExchangeRate(_ rate: Decimal) throws {
        try validateExchangeRate(rate)
        // Existing budgets keep their saved conversion rate.
        try commit { $0.usdToDOPRate = rate }
    }

    func setBudget(categoryID: UUID, month: Date,
                   firstHalfAmount: Decimal, secondHalfAmount: Decimal,
                   currency: BudgetCurrency? = nil, exchangeRate: Decimal? = nil) throws {
        try validateAmount(firstHalfAmount, allowsZero: true)
        try validateAmount(secondHalfAmount, allowsZero: true)
        guard let category = category(categoryID) else { throw FinanceStoreError.invalidCategory }
        guard !category.isArchived else { throw CategoryLifecycleError.archivedCategory }
        guard children(of: categoryID).isEmpty else { throw FinanceStoreError.categoryHasSubcategories }
        let currency = currency ?? category.preferredCurrency
        let appliedRate: Decimal?
        let firstDOP: Decimal
        let secondDOP: Decimal
        if currency == .usd {
            guard let rate = exchangeRate ?? data.usdToDOPRate else {
                throw FinanceStoreError.missingExchangeRate
            }
            try validateExchangeRate(rate)
            appliedRate = rate
            firstDOP = Money.convertToDOP(firstHalfAmount, rate: rate)
            secondDOP = Money.convertToDOP(secondHalfAmount, rate: rate)
        } else {
            appliedRate = nil
            firstDOP = firstHalfAmount
            secondDOP = secondHalfAmount
        }
        let start = MonthCalendar.startOfMonth(month)
        try commit {
            $0.budgets.removeAll { $0.categoryID == categoryID && $0.month >= start }
            $0.budgets.append(.init(categoryID: categoryID, month: start,
                                   limit: firstDOP + secondDOP,
                                   firstHalfAmount: firstHalfAmount,
                                   secondHalfAmount: secondHalfAmount,
                                   currencyCode: currency.rawValue, exchangeRate: appliedRate))
        }
    }

    private func validateExchangeRate(_ rate: Decimal) throws {
        guard Money.parseExchangeRate(Money.input(rate)) == rate else {
            throw FinanceStoreError.invalidExchangeRate
        }
    }

    private func validateAmount(_ amount: Decimal, allowsZero: Bool = false) throws {
        guard let parsed = Money.parse(Money.input(amount), allowsZero: allowsZero),
              parsed == amount else {
            throw allowsZero ? FinanceStoreError.invalidBudgetAmount : FinanceStoreError.invalidAmount
        }
    }

    private func validatedCategoryName(_ name: String, kind: MovementKind,
                                       parentID: UUID? = nil, excluding id: UUID? = nil) throws -> String {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw FinanceStoreError.emptyCategoryName }
        guard !data.categories.contains(where: {
            $0.id != id && $0.kind == kind && $0.parentID == parentID &&
            $0.name.compare(clean, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }) else { throw FinanceStoreError.duplicateCategoryName }
        return clean
    }

    // Publish the new snapshot only after persistence succeeds.
    func commit(_ change: (inout FinanceData) -> Void) throws {
        guard loadError == nil, let repository else { throw CocoaError(.fileReadUnknown) }
        var next = data
        change(&next)
        try repository.save(next)
        data = next
    }
}
