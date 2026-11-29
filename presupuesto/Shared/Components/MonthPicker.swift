import SwiftUI

struct MonthPicker: View {
    @Binding var month: Date

    var body: some View {
        HStack {
            Button("Mes anterior", systemImage: "chevron.left") { move(-1) }
                .labelStyle(.iconOnly)
            Spacer()
            Text(month, format: MonthCalendar.monthFormat)
                .font(.headline).multilineTextAlignment(.center)
            Spacer()
            Button("Mes siguiente", systemImage: "chevron.right") { move(1) }
                .labelStyle(.iconOnly)
        }
        // Keep each arrow independent inside a List row.
        .buttonStyle(.borderless)
        .padding(.vertical, 8)
    }

    private func move(_ value: Int) {
        if let next = MonthCalendar.addingMonths(value, to: month) {
            month = next
        }
    }
}
