import Foundation
import Testing

@Suite("Money: validación y conversión")
nonisolated struct MoneyTests {
    @Test(arguments: ["1", "1.25", "1,25", "  1.25\n", "0001.25", "999999999999"])
    func acceptsPositiveAmounts(input: String) throws {
        // Arrange / Act
        let amount = try #require(Money.parse(input))
        // Assert
        #expect(amount > 0)
        #expect(amount <= 999_999_999_999)
    }

    @Test(arguments: ["1.25", "1,25", "001.25", " 1.25 "])
    func decimalSeparatorsPreserveExactValue(input: String) {
        let expected = decimal("1.25")
        let amount = Money.parse(input)
        #expect(amount == expected)
    }

    @Test(arguments: ["0", "0.00", "0,00"])
    func zeroRequiresExplicitPermission(input: String) {
        let positiveOnly = Money.parse(input)
        let allowingZero = Money.parse(input, allowsZero: true)
        #expect(positiveOnly == nil)
        #expect(allowingZero == 0)
    }

    @Test(arguments: ["-1", "-0.01", "-0", "", " ", "abc", "+1", ".5", ",5",
                      "1.2.3", "1,2,3", "1,234.56", "1 000", "1e3", "NaN", "∞",
                      "１２", "١٢", "1.001", "1.000", "1000000000000"])
    func rejectsInvalidAmounts(input: String) {
        let amount = Money.parse(input, allowsZero: true)
        #expect(amount == nil)
    }

    @Test(arguments: [("0.01", "0.01"), ("999999999998.99", "999999999998.99"),
                      ("1.20", "1.2")])
    func parsesWithoutBinaryFloatingPointLoss(input: String, expected: String) {
        let result = Money.parse(input)
        #expect(result == decimal(expected))
    }

    @Test(arguments: ["0", "-1", "0.00001", "1.23456", "1000000.0001", "1000001", "NaN", ""])
    func rejectsInvalidExchangeRates(input: String) {
        let rate = Money.parseExchangeRate(input)
        #expect(rate == nil)
    }

    @Test(arguments: [("0.0001", "0.0001"), ("60,1234", "60.1234"), ("1000000", "1000000")])
    func acceptsExchangeRateBoundaries(input: String, expected: String) {
        let rate = Money.parseExchangeRate(input)
        #expect(rate == decimal(expected))
    }

    @Test(arguments: [("1", "60", "60"), ("10.25", "60.1234", "616.26"),
                      ("1", "1.0049", "1.00"), ("1", "1.005", "1.01"),
                      ("1", "1.0051", "1.01"), ("0", "60", "0"),
                      ("0.01", "0.5", "0.01"), ("0.01", "0.4999", "0")])
    func convertsUSDToDOPWithTwoDecimalRounding(amount: String, rate: String, expected: String) {
        let source = decimal(amount)
        let exchangeRate = decimal(rate)
        let converted = Money.convertToDOP(source, rate: exchangeRate)
        #expect(converted == decimal(expected))
    }

    @Test(arguments: ["0", "0.01", "1.25", "999999999998.99"])
    func inputRoundTripsAcceptedAmounts(value: String) {
        let amount = decimal(value)
        let input = Money.input(amount)
        #expect(Money.parse(input, allowsZero: true) == amount)
    }

    @Test("Caracterización: se acepta un separador decimal final", arguments: ["1.", "1,"])
    func trailingDecimalSeparatorIsCurrentlyAccepted(input: String) {
        let amount = Money.parse(input)
        #expect(amount == 1)
    }
}
