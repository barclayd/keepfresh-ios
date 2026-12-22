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

        NewDateView(verb: "Open", item: item, nameColor: .watchOpen, newDate: shorter, circumstance: "once open") {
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
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.7), trigger: isOpened)
    }

    private func open(expiryDate: Date?) {
        isOpened = true
        store.open(item, expiryDate: expiryDate)
        dismiss()
    }
}
