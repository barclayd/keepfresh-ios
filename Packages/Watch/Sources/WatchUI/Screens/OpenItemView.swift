import Extensions
import Models
import SwiftUI
import WatchKitchen

/// Opening something can bring its date forward. Shows the old date and the new one, and lets either win.
struct OpenItemView: View {
    @Environment(KitchenStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var isOpened = false

    let item: InventoryItem

    var body: some View {
        let shorter = store.kitchen.expiryDateOnceOpened(item).flatMap { $0 < item.expiryDate ? $0 : nil }
        let date = shorter ?? item.expiryDate
        let color = ConsumptionUrgency(expiringOn: date).watchColor

        GeometryReader { screen in
            let unit = screen.size.width / WatchScale.designWidth

            VStack(spacing: 0) {
                Text(
                    "\(Text("Open").foregroundStyle(Color.watchSecondary)) \(Text(item.product.displayName).foregroundStyle(Color.watchOpen))")
                    .font(.system(size: 16 * unit, weight: .bold, design: .rounded))
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24 * unit)
                    .frame(maxHeight: 40 * unit)

                VStack(spacing: 0) {
                    if shorter != nil {
                        Text(item.expiryDate, format: .dateTime.day().month(.abbreviated))
                            .font(.system(size: 15 * unit, design: .rounded))
                            .strikethrough()
                            .foregroundStyle(Color.watchStruckOut)
                            .accessibilityLabel("Was \(item.expiryDate.formatted(date: .long, time: .omitted))")
                    }
                    Text(date, format: .dateTime.day().month(.abbreviated))
                        .font(.shrikhand(41 * unit))
                        .foregroundStyle(color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    HStack(spacing: 4) {
                        if shorter != nil {
                            Image(systemName: "sparkle").foregroundStyle(Color.watchSparkle)
                        }
                        Text(shorter == nil ? "Date stays the same" : "\(date.time(.until).plainLabel) once open")
                    }
                    .font(.system(size: max(14 * unit, 12), design: .rounded))
                    .foregroundStyle(Color.watchSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                }
                .frame(maxHeight: .infinity)
                .padding(.horizontal, 20 * unit)

                HStack(spacing: 9 * unit) {
                    if let shorter {
                        Button("Keep") { open(expiryDate: nil) }
                            .buttonStyle(.pill)
                        Button("Shorten") { open(expiryDate: shorter) }
                            .buttonStyle(.pillDone)
                            .handGestureShortcut(.primaryAction)
                    } else {
                        Button("Open") { open(expiryDate: nil) }
                            .buttonStyle(.pillOpen)
                            .handGestureShortcut(.primaryAction)
                    }
                }
                .padding(.horizontal, 20 * unit)
            }
            .padding(.top, 54 * unit)
            .padding(.bottom, 14.5 * unit)
        }
        .ignoresSafeArea()
        .overlay { EdgeRing(progress: 1, color: color.opacity(0.6)) }
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.7), trigger: isOpened)
    }

    private func open(expiryDate: Date?) {
        isOpened = true
        store.open(item, expiryDate: expiryDate)
        dismiss()
    }
}
