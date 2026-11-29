import Foundation

nonisolated enum Money {
    static func text(_ amount: Decimal, currency: BudgetCurrency = .dop) -> String {
        amount.formatted(.currency(code: currency.rawValue).locale(Locale(identifier: "es_DO")))
    }

    static func parse(_ text: String, allowsZero: Bool = false, decimalPlaces: Int = 2) -> Decimal? {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        let pieces = clean.split(separator: ".", omittingEmptySubsequences: false)
        guard pieces.count <= 2, pieces.first?.isEmpty == false,
              pieces.allSatisfy({ $0.allSatisfy({ $0.isASCII && $0.isNumber }) }),
              pieces.count == 1 || pieces[1].count <= decimalPlaces,
              let value = Decimal(string: clean, locale: Locale(identifier: "en_US_POSIX")),
              value >= 0, (allowsZero || value > 0), value <= 999_999_999_999 else { return nil }
        return value
    }

    static func parseExchangeRate(_ text: String) -> Decimal? {
        guard let rate = parse(text, decimalPlaces: 4), rate <= 1_000_000 else { return nil }
        return rate
    }

    static func convertToDOP(_ amount: Decimal, rate: Decimal) -> Decimal {
        var product = amount * rate
        var rounded = Decimal.zero
        NSDecimalRound(&rounded, &product, 2, .plain)
        return rounded
    }

    static func input(_ amount: Decimal) -> String {
        NSDecimalNumber(decimal: amount).stringValue
    }
}
