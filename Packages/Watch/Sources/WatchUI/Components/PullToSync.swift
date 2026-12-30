import SwiftUI
import WatchKitchen

private struct PullToSync: ViewModifier {
    @Environment(KitchenStore.self) private var store

    func body(content: Content) -> some View {
        content.refreshable {
            // Leaving the screen cancels this, and a cancelled fetch would look like one that failed.
            await Task { await store.refresh() }.value
        }
    }
}

extension View {
    /// Pull down to sync by hand.
    func pullToSync() -> some View {
        modifier(PullToSync())
    }
}
