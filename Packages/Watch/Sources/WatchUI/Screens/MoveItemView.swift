import Models
import SwiftUI
import WatchKitchen

/// Confirms a move that a notification suggested, with the date the food will last until in its new place.
struct MoveItemView: View {
    @Environment(KitchenStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var isMoved = false

    let item: InventoryItem
    let place: StorageLocation

    var body: some View {
        let newDate = store.kitchen.expiryDate(moving: item, to: place)

        NewDateView(
            verb: "Move",
            item: item,
            nameColor: place.watchColor,
            newDate: newDate,
            circumstance: "in the \(place.rawValue.lowercased())")
        {
            Button(place.rawValue, systemImage: place.icon) {
                isMoved = true
                store.move(item, to: place, expiryDate: newDate)
                dismiss()
            }
            .buttonStyle(.pillOpen)
            .handGestureShortcut(.primaryAction)
            .accessibilityLabel("Move to \(place.rawValue.lowercased())")
        }
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.7), trigger: isMoved)
    }
}
