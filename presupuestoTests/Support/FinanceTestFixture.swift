import Foundation
import SwiftData
import Testing

nonisolated enum TestDates {
    static func calendar(timeZone: String = "UTC") -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = TimeZone(identifier: timeZone)!
        return calendar
    }

    static func date(_ year: Int = 2024, _ month: Int = 1, _ day: Int = 1,
                     hour: Int = 0, minute: Int = 0, second: Int = 0,
                     calendar: Calendar = calendar()) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day,
                                          hour: hour, minute: minute, second: second))!
    }

    // Store APIs use Calendar.current internally. Construct their dates with that
    // same calendar rather than changing process-wide locale or time-zone state.
    static func storeDate(_ year: Int = 2024, _ month: Int = 1, _ day: Int = 1) -> Date {
        date(year, month, day, calendar: .current)
    }
}

nonisolated func decimal(_ value: String) -> Decimal {
    Decimal(string: value, locale: Locale(identifier: "en_US_POSIX"))!
}

@MainActor
struct FinanceTestFixture {
    let container: ModelContainer
    let repository: FinanceRepository
    let store: FinanceStore

    init(data: FinanceData = FinanceData()) throws {
        container = try FinancePersistence.makeContainer(inMemory: true)
        repository = FinanceRepository(container: container)
        _ = try repository.load()
        try repository.replaceSnapshot(data)
        store = FinanceStore(repository: repository)
        try #require(store.loadError == nil)
    }

    func category(_ name: String = "Comida", kind: MovementKind = .expense,
                  parentID: UUID? = nil, currency: BudgetCurrency = .dop) throws -> FinanceCategory {
        try store.createCategory(name: name, kind: kind, parentID: parentID,
                                 preferredCurrency: currency)
    }

    func movement(category: FinanceCategory, amount: Decimal = 10,
                  date: Date = TestDates.storeDate(), note: String = "") -> Movement {
        Movement(kind: category.kind, amount: amount, date: date,
                 categoryID: category.id, note: note)
    }
}
