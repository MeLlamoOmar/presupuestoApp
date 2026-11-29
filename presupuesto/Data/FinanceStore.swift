import Foundation
import Observation

typealias FinanceStoreError = FinanceDomainError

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
        let record = try movement.validated(in: data, replacing: existing)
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
        let result = try CategoryRules(data: data).create(id: UUID(), generalID: UUID(), name: name,
                                                          kind: kind, parentID: parentID,
                                                          preferredCurrency: preferredCurrency,
                                                          appearance: appearance,
                                                          inheritsAppearance: inheritsAppearance,
                                                          transferHistoryToGeneral: transferHistoryToGeneral)
        try commit(result.changes)
        return result.category
    }

    func updateCategory(id: UUID, name: String, preferredCurrency: BudgetCurrency,
                        appearance: CategoryAppearance? = nil, inheritsAppearance: Bool? = nil) throws {
        try commit(CategoryRules(data: data).update(id: id, name: name, preferredCurrency: preferredCurrency,
                                                   appearance: appearance, inheritsAppearance: inheritsAppearance))
    }

    func renameCategory(id: UUID, name: String) throws {
        guard let category = category(id) else { throw FinanceStoreError.invalidCategory }
        try updateCategory(id: id, name: name, preferredCurrency: category.preferredCurrency)
    }

    func setExchangeRate(_ rate: Decimal) throws {
        try FinanceValidation.validateExchangeRate(rate)
        // Existing budgets keep their saved conversion rate.
        try commit(FinanceChanges(exchangeRate: data.usdToDOPRate == rate ? nil : rate))
    }

    func setBudget(categoryID: UUID, month: Date,
                   firstHalfAmount: Decimal, secondHalfAmount: Decimal,
                   currency: BudgetCurrency? = nil, exchangeRate: Decimal? = nil,
                   scope: BudgetUpdateScope = .untilNextRule, confirmedReplacement: Bool = false) throws {
        try commit(BudgetRules(data: data).replace(id: UUID(), continuationID: UUID(), categoryID: categoryID, month: month,
                                                  firstHalfAmount: firstHalfAmount, secondHalfAmount: secondHalfAmount,
                                                  currency: currency, exchangeRate: exchangeRate, scope: scope,
                                                  confirmedReplacement: confirmedReplacement))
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
