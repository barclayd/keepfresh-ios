import Extensions
import Models
import SwiftUI
import WatchKitchen

/// Everything in the kitchen, soonest to go off first.
struct TodayView: View {
    @Environment(KitchenStore.self) private var store
    @Environment(Navigator.self) private var navigator

    var body: some View {
        content
            .navigationBarBackButtonHidden()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    CornerButton(title: "Menu", systemImage: "line.3.horizontal") { navigator.goBack() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    CornerButton(title: "Shop", systemImage: "cart", tint: .watchBlue) { navigator.show(.shop) }
                }
            }
            .watchTitle("Today", color: .watchGreen)
    }

    @ViewBuilder
    private var content: some View {
        if !store.kitchen.inventory.isEmpty {
            List {
                ForEach(store.kitchen.inventory) { item in
                    Button { navigator.show(.item(item.id, among: nil)) } label: {
                        InventoryRow(item: item)
                    }
                    .buttonStyle(.plain)
                    .watchRowBackground()
                    .itemSwipeActions(for: item)
                }
                StaleNote()
            }
        } else if store.kitchen.refreshedAt == nil {
            switch store.status {
            case .ready, .refreshing: ProgressView()
            case .needsPhone: NeedsPhoneScreen()
            case .offline, .failed:
                EmptyScreen(title: "No connection", message: "KeepFresh will try again when you next open it.")
            }
        } else {
            EmptyScreen(title: "All used up", message: "Nothing left to eat")
        }
    }
}

struct InventoryRow: View {
    let item: InventoryItem

    var body: some View {
        WatchRow(icon: item.product.category.icon, name: item.product.displayName) {
            PlaceLabel(place: item.storageLocation)
        } accessory: {
            CountdownRing(item: item)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.product.displayName)
        .accessibilityValue("\(item.expiryDate.time(.until).spoken), \(item.storageLocation.rawValue)")
        .accessibilityAddTraits(.isButton)
    }
}

private struct ItemSwipeActions: ViewModifier {
    @Environment(Navigator.self) private var navigator
    let item: InventoryItem

    func body(content: Content) -> some View {
        content.swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("Done", systemImage: "checkmark") { navigator.sheet = .finish(item) }
                .tint(.watchDone)
                .foregroundStyle(Color.watchDoneText)
            if item.canBeOpened {
                Button("Open", systemImage: "shippingbox") { navigator.sheet = .open(item) }
                    .tint(.watchOpen)
                    .foregroundStyle(Color.watchOpenText)
            }
        }
    }
}

extension View {
    func itemSwipeActions(for item: InventoryItem) -> some View {
        modifier(ItemSwipeActions(item: item))
    }
}

extension InventoryItem {
    /// Opening something that's already gone off wouldn't tell us anything.
    var canBeOpened: Bool {
        status == .unopened && expiryDate.time(.until).totalDays >= 0
    }
}

/// Says when what's on screen might be out of date, and what to do about it.
struct StaleNote: View {
    @Environment(KitchenStore.self) private var store

    var body: some View {
        if let message {
            Text(message)
                .watchFont(12)
                .foregroundStyle(Color.watchSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
        }
    }

    private var message: String? {
        switch store.status {
        case .ready, .refreshing: nil
        case .needsPhone: "Open KeepFresh on your iPhone to update"
        case .offline: "You're offline. Changes will be sent later"
        case .failed: "Couldn't update just now"
        }
    }
}
