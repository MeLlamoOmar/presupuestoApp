import Foundation

nonisolated enum FinanceDomainError: LocalizedError {
    case invalidAmount
    case invalidExchangeRate
    case missingExchangeRate
    case invalidBudgetAmount
    case budgetReplacementRequiresConfirmation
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
        case .budgetReplacementRequiresConfirmation:
            "Confirma el reemplazo de las planificaciones guardadas antes de continuar."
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

nonisolated enum CategoryLifecycleError: LocalizedError {
    case archivedCategory, hasDependencies

    var errorDescription: String? {
        switch self {
        case .archivedCategory: "Restaura la categoría antes de asignarle nuevos movimientos o presupuestos."
        case .hasDependencies: "Solo se pueden eliminar categorías sin movimientos, presupuestos ni subcategorías. Archívala para conservar su historial."
        }
    }
}

nonisolated enum FinanceValidation {
    static func validateExchangeRate(_ rate: Decimal) throws {
        guard Money.parseExchangeRate(Money.input(rate)) == rate else {
            throw FinanceDomainError.invalidExchangeRate
        }
    }

    static func validateAmount(_ amount: Decimal, allowsZero: Bool = false) throws {
        guard let parsed = Money.parse(Money.input(amount), allowsZero: allowsZero),
              parsed == amount else {
            throw allowsZero ? FinanceDomainError.invalidBudgetAmount : FinanceDomainError.invalidAmount
        }
    }
}

extension Movement {
    nonisolated func validated(in data: FinanceData, replacing existing: Movement?) throws -> Movement {
        try FinanceValidation.validateAmount(amount)
        guard let category = data.categories.first(where: { $0.id == categoryID }), category.kind == kind else {
            throw FinanceDomainError.invalidCategory
        }
        if category.isArchived {
            guard let existing, existing.id == id, existing.categoryID == category.id else {
                throw CategoryLifecycleError.archivedCategory
            }
        }
        guard !data.categories.contains(where: { $0.parentID == category.id }) else {
            throw FinanceDomainError.categoryHasSubcategories
        }
        var record = self
        record.note = record.note.trimmingCharacters(in: .whitespacesAndNewlines)
        return record
    }
}
