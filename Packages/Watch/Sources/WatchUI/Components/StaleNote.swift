import SwiftUI
import WatchKitchen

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
