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
    @ObservationIgnored private let repository: (any FinanceRepositoryProtocol)?

    init(repository: any FinanceRepositoryProtocol, legacyURL: URL? = nil) {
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
        let existing = data.movements.first { $0.id == movement.id }
        try validateAmount(movement.amount)
        guard let category = data.categories.first(where: { $0.id == movement.categoryID }), category.kind == movement.kind else {
            throw FinanceStoreError.invalidCategory
        }
        if category.isArchived {
            guard let existing, existing.id == movement.id, existing.categoryID == category.id else {
                throw CategoryLifecycleError.archivedCategory
            }
        }
        guard !data.categories.contains(where: { $0.parentID == category.id }) else {
            throw FinanceStoreError.categoryHasSubcategories
        }
        var record = movement
        record.note = record.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if let existing {
            try commit(FinanceChanges(movements: existing == record ? [] : [.update(record)]))
        } else {
            try commit(FinanceChanges(movements: [.insert(record)]))
        }
    }

    func deleteMovement(id: UUID) throws {
        let exists = data.movements.contains { $0.id == id }
        try commit(FinanceChanges(movements: exists ? [.delete(id)] : []))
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
        var changes = FinanceChanges(categories: [.insert(created)])
        if let parent, needsGeneral {
            // Move existing direct records together so the parent becomes an aggregate.
            let general: FinanceCategory
            if clean.compare("General", options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame {
                general = created
            } else if let existing = data.categories.first(where: {
                $0.parentID == parent.id &&
                $0.name.compare("General", options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            }) {
                general = existing
            } else {
                general = FinanceCategory(name: "General", kind: kind, symbol: parent.symbol,
                                          parentID: parent.id,
                                          preferredCurrencyCode: parent.preferredCurrency.rawValue,
                                          colorCode: parent.colorCode, inheritsAppearance: true)
                changes.categories.append(.insert(general))
            }
            for var movement in data.movements where movement.categoryID == parent.id {
                movement.categoryID = general.id
                changes.movements.append(.update(movement))
            }
            for var budget in data.budgets where budget.categoryID == parent.id {
                budget.categoryID = general.id
                changes.budgets.append(.update(budget))
            }
        }
        try commit(changes)
        return created
    }

    func updateCategory(id: UUID, name: String, preferredCurrency: BudgetCurrency,
                        appearance: CategoryAppearance? = nil, inheritsAppearance: Bool? = nil) throws {
        guard let existing = category(id) else { throw FinanceStoreError.invalidCategory }
        let clean = try validatedCategoryName(name, kind: existing.kind,
                                             parentID: existing.parentID, excluding: id)
        var updated = existing
        if let appearance {
            updated.symbol = appearance.symbol
            updated.colorCode = appearance.color.rawValue
        }
        if let inheritsAppearance {
            updated.inheritsAppearance = existing.parentID != nil && inheritsAppearance
        }
        updated.name = clean
        updated.preferredCurrencyCode = preferredCurrency.rawValue
        try commit(FinanceChanges(categories: updated == existing ? [] : [.update(updated)]))
    }

    func renameCategory(id: UUID, name: String) throws {
        guard let category = category(id) else { throw FinanceStoreError.invalidCategory }
        try updateCategory(id: id, name: name, preferredCurrency: category.preferredCurrency)
    }

    func setExchangeRate(_ rate: Decimal) throws {
        try validateExchangeRate(rate)
        // Existing budgets keep their saved conversion rate.
        try commit(FinanceChanges(exchangeRate: data.usdToDOPRate == rate ? nil : rate))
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
        var changes = FinanceChanges()
        for budget in data.budgets where budget.categoryID == categoryID && budget.month >= start {
            changes.budgets.append(.delete(budget.id))
        }
        changes.budgets.append(.insert(.init(categoryID: categoryID, month: start,
                                             limit: firstDOP + secondDOP,
                                             firstHalfAmount: firstHalfAmount,
                                             secondHalfAmount: secondHalfAmount,
                                             currencyCode: currency.rawValue, exchangeRate: appliedRate)))
        try commit(changes)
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
    func commit(_ changes: FinanceChanges) throws {
        guard loadError == nil, let repository else { throw CocoaError(.fileReadUnknown) }
        guard !changes.isEmpty else { return }
        let next = try changes.applying(to: data)
        try repository.apply(changes)
        data = next
    }
}
