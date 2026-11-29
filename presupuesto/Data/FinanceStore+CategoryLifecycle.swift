import Foundation

extension FinanceStore {
    func hasDirectHistory(_ id: UUID) -> Bool {
        CategoryRules(data: data).hasDirectHistory(id)
    }

    func hasDeletionDependencies(_ id: UUID) -> Bool {
        CategoryRules(data: data).hasDeletionDependencies(id)
    }

    func archiveCategory(id: UUID, now: Date = Date()) throws {
        try commit(CategoryRules(data: data).archive(id: id, now: now, batch: UUID(), calendar: MonthCalendar.financial))
    }

    func restoreCategory(id: UUID) throws {
        try commit(CategoryRules(data: data).restore(id: id))
    }

    func deleteCategory(id: UUID) throws {
        try commit(CategoryRules(data: data).delete(id: id))
    }
}
