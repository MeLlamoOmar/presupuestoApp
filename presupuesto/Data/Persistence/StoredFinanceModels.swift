import Foundation
import SwiftData

// Value snapshots keep unsaved form edits separate from SwiftData's live objects.
protocol FinanceRecord: PersistentModel {
    associatedtype Value: Identifiable & Equatable where Value.ID == UUID
    var id: UUID { get }
    var position: Int { get set }
    var value: Value { get }
    init(value: Value, position: Int)
    func apply(_ value: Value)
}

@Model
final class StoredCategory: FinanceRecord {
    @Attribute(.unique) var id: UUID
    var name: String
    var kind: MovementKind
    var symbol: String
    var parentID: UUID? = nil
    var preferredCurrencyCode: String? = nil
    var colorCode: String? = nil
    var inheritsAppearance: Bool? = nil
    var archivedAt: Date? = nil
    var archiveBatchID: UUID? = nil
    var position: Int

    init(value: FinanceCategory, position: Int) {
        id = value.id
        name = value.name
        kind = value.kind
        symbol = value.symbol
        parentID = value.parentID
        preferredCurrencyCode = value.preferredCurrencyCode
        colorCode = value.colorCode
        inheritsAppearance = value.inheritsAppearance
        archivedAt = value.archivedAt
        archiveBatchID = value.archiveBatchID
        self.position = position
    }

    var value: FinanceCategory {
        FinanceCategory(id: id, name: name, kind: kind, symbol: symbol,
                        parentID: parentID, preferredCurrencyCode: preferredCurrencyCode,
                        colorCode: colorCode, inheritsAppearance: inheritsAppearance,
                        archivedAt: archivedAt, archiveBatchID: archiveBatchID)
    }

    func apply(_ value: FinanceCategory) {
        if archivedAt != value.archivedAt { archivedAt = value.archivedAt }
        if archiveBatchID != value.archiveBatchID { archiveBatchID = value.archiveBatchID }
        if colorCode != value.colorCode { colorCode = value.colorCode }
        if inheritsAppearance != value.inheritsAppearance { inheritsAppearance = value.inheritsAppearance }
        if name != value.name { name = value.name }
        if kind != value.kind { kind = value.kind }
        if symbol != value.symbol { symbol = value.symbol }
        if parentID != value.parentID { parentID = value.parentID }
        if preferredCurrencyCode != value.preferredCurrencyCode { preferredCurrencyCode = value.preferredCurrencyCode }
    }
}

@Model
final class StoredMovement: FinanceRecord {
    @Attribute(.unique) var id: UUID
    var kind: MovementKind
    var amount: Decimal
    var date: Date
    var categoryID: UUID
    var note: String
    var position: Int

    init(value: Movement, position: Int) {
        id = value.id
        kind = value.kind
        amount = value.amount
        date = value.date
        categoryID = value.categoryID
        note = value.note
        self.position = position
    }

    var value: Movement {
        Movement(id: id, kind: kind, amount: amount, date: date, categoryID: categoryID, note: note)
    }

    func apply(_ value: Movement) {
        if kind != value.kind { kind = value.kind }
        if amount != value.amount { amount = value.amount }
        if date != value.date { date = value.date }
        if categoryID != value.categoryID { categoryID = value.categoryID }
        if note != value.note { note = value.note }
    }
}

@Model
final class StoredBudgetRule: FinanceRecord {
    @Attribute(.unique) var id: UUID
    var categoryID: UUID
    var month: Date
    var limit: Decimal
    // Optional attributes preserve existing monthly rules during migration.
    var firstHalfAmount: Decimal? = nil
    var secondHalfAmount: Decimal? = nil
    var currencyCode: String? = nil
    var exchangeRate: Decimal? = nil
    var endsBefore: Date? = nil
    var position: Int

    init(value: BudgetRule, position: Int) {
        id = value.id
        categoryID = value.categoryID
        month = value.month
        limit = value.limit
        firstHalfAmount = value.firstHalfAmount
        secondHalfAmount = value.secondHalfAmount
        currencyCode = value.currencyCode
        exchangeRate = value.exchangeRate
        endsBefore = value.endsBefore
        self.position = position
    }

    var value: BudgetRule {
        BudgetRule(id: id, categoryID: categoryID, month: month, limit: limit,
                   firstHalfAmount: firstHalfAmount, secondHalfAmount: secondHalfAmount,
                   currencyCode: currencyCode, exchangeRate: exchangeRate, endsBefore: endsBefore)
    }

    func apply(_ value: BudgetRule) {
        if categoryID != value.categoryID { categoryID = value.categoryID }
        if month != value.month { month = value.month }
        if endsBefore != value.endsBefore { endsBefore = value.endsBefore }
        if limit != value.limit { limit = value.limit }
        if firstHalfAmount != value.firstHalfAmount { firstHalfAmount = value.firstHalfAmount }
        if secondHalfAmount != value.secondHalfAmount { secondHalfAmount = value.secondHalfAmount }
        if currencyCode != value.currencyCode { currencyCode = value.currencyCode }
        if exchangeRate != value.exchangeRate { exchangeRate = value.exchangeRate }
    }
}

@Model
final class FinanceInitialization {
    @Attribute(.unique) var key: String

    init() {
        key = "initial-data-v1"
    }
}

@Model
final class StoredExchangeRate {
    static let defaultKey = "usd-to-dop"

    @Attribute(.unique) var key: String
    var rate: Decimal

    init(rate: Decimal) {
        key = Self.defaultKey
        self.rate = rate
    }
}
