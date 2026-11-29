import Foundation

nonisolated struct CategoryRules {
    let data: FinanceData

    func create(id: UUID, generalID: UUID, name: String, kind: MovementKind, parentID: UUID?,
                        preferredCurrency: BudgetCurrency?,
                        appearance: CategoryAppearance,
                        inheritsAppearance: Bool, transferHistoryToGeneral: Bool)
        throws -> (category: FinanceCategory, changes: FinanceChanges) {
        let parent: FinanceCategory?
        if let parentID {
            guard let candidate = category(parentID), candidate.parentID == nil, !candidate.isArchived,
                  candidate.kind == kind else { throw FinanceDomainError.invalidParentCategory }
            parent = candidate
        } else {
            parent = nil
        }
        let clean = try validatedCategoryName(name, kind: kind, parentID: parentID)
        let currency = preferredCurrency ?? parent?.preferredCurrency ?? .dop
        let created = FinanceCategory(id: id, name: clean, kind: kind, symbol: appearance.symbol,
                                      parentID: parentID, preferredCurrencyCode: currency.rawValue,
                                      colorCode: appearance.color.rawValue,
                                      inheritsAppearance: parentID != nil && inheritsAppearance)
        let needsGeneral = parent.map { hasDirectHistory($0.id) } ?? false
        guard !needsGeneral || transferHistoryToGeneral else { throw FinanceDomainError.transferRequiresConsent }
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
                general = FinanceCategory(id: generalID, name: "General", kind: kind, symbol: parent.symbol,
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
        return (created, changes)
    }

    func update(id: UUID, name: String, preferredCurrency: BudgetCurrency,
                        appearance: CategoryAppearance? = nil, inheritsAppearance: Bool? = nil) throws -> FinanceChanges {
        guard let existing = category(id) else { throw FinanceDomainError.invalidCategory }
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
        return FinanceChanges(categories: updated == existing ? [] : [.update(updated)])
    }

    func hasDirectHistory(_ id: UUID) -> Bool {
        data.movements.contains { $0.categoryID == id } || data.budgets.contains { $0.categoryID == id }
    }

    func hasDeletionDependencies(_ id: UUID) -> Bool {
        hasDirectHistory(id) || !children(of: id).isEmpty
    }

    func archive(id: UUID, now: Date, batch: UUID, calendar: Calendar) throws -> FinanceChanges {
        guard let source = category(id), !source.isArchived else { throw FinanceDomainError.invalidCategory }
        let ids = Set([id] + children(of: id).map(\.id))
        guard let next = YearMonth(now, calendar: calendar)?.addingMonths(1),
              let nextMonth = next.start(in: calendar) else {
            throw FinanceDomainError.invalidBudgetAmount
        }
        var changes = FinanceChanges()
        // Previously archived children keep their original batch.
        let newlyArchived = Set(data.categories.filter { ids.contains($0.id) && !$0.isArchived }.map(\.id))
        for var category in data.categories where newlyArchived.contains(category.id) {
            category.archivedAt = now
            category.archiveBatchID = batch
            changes.categories.append(.update(category))
        }
        for var budget in data.budgets where newlyArchived.contains(budget.categoryID) {
            let currentEnd = budget.endsBefore.flatMap(MonthCalendar.storedBudgetMonth)
            if currentEnd.map({ next < $0 }) ?? true {
                budget.endsBefore = nextMonth
                changes.budgets.append(.update(budget))
            }
        }
        return changes
    }

    func restore(id: UUID) throws -> FinanceChanges {
        guard let source = category(id), source.isArchived else { throw FinanceDomainError.invalidCategory }
        var ids: Set<UUID> = [id]
        if source.parentID == nil, let batch = source.archiveBatchID {
            ids.formUnion(children(of: id).filter { $0.archiveBatchID == batch }.map(\.id))
        }
        if let parentID = source.parentID { ids.insert(parentID) }
        var changes = FinanceChanges()
        for var category in data.categories where ids.contains(category.id) &&
            (category.archivedAt != nil || category.archiveBatchID != nil) {
            category.archivedAt = nil
            category.archiveBatchID = nil
            changes.categories.append(.update(category))
        }
        // Budget end dates remain unchanged. Planning again is always explicit.
        return changes
    }

    func delete(id: UUID) throws -> FinanceChanges {
        guard category(id) != nil else { throw FinanceDomainError.invalidCategory }
        guard !hasDeletionDependencies(id) else { throw CategoryLifecycleError.hasDependencies }
        return FinanceChanges(categories: [.delete(id)])
    }

    private func validatedCategoryName(_ name: String, kind: MovementKind,
                                       parentID: UUID? = nil, excluding id: UUID? = nil) throws -> String {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw FinanceDomainError.emptyCategoryName }
        guard !data.categories.contains(where: {
            $0.id != id && $0.kind == kind && $0.parentID == parentID &&
            $0.name.compare(clean, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }) else { throw FinanceDomainError.duplicateCategoryName }
        return clean
    }

    private func category(_ id: UUID) -> FinanceCategory? {
        data.categories.first { $0.id == id }
    }

    private func children(of id: UUID) -> [FinanceCategory] {
        data.categories.filter { $0.parentID == id }
    }
}
