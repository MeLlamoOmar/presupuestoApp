import SwiftUI

struct AmountField: View {
    let title: String
    @Binding var text: String
    var allowsZero = false
    var decimalPlaces = 2

    var body: some View {
        TextField(title, text: $text)
            #if os(iOS)
            .keyboardType(.decimalPad)
            #endif
            .accessibilityHint(allowsZero
                ? "Importe igual o mayor que cero con hasta \(decimalPlaces) decimales, sin separador de miles"
                : "Importe positivo con hasta \(decimalPlaces) decimales, sin separador de miles")
    }
}
