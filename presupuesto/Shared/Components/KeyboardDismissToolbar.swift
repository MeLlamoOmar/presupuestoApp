import SwiftUI

struct KeyboardDismissToolbar: ToolbarContent {
    let dismissKeyboard: () -> Void

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Listo", action: dismissKeyboard)
                .accessibilityHint("Cierra el teclado sin guardar ni descartar los cambios")
        }
    }
}
