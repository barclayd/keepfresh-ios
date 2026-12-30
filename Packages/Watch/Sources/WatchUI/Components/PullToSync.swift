import SwiftUI
import WatchKitchen

/// watchOS ignores `refreshable`, so this follows the pull itself.
private struct PullToSync: ViewModifier {
    private enum Position {
        case scrolled, top, pulled
    }

    @Environment(KitchenStore.self) private var store
    @State private var lastScrolled = Date.distantPast
    @State private var isPulled = false
    @State private var isSyncing = false

    private let spinnerHeight: CGFloat = 36

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                Color.clear.frame(height: isSyncing ? spinnerHeight : 0)
            }
            .overlay(alignment: .top) {
                if isPulled || isSyncing {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .frame(height: spinnerHeight)
                        .accessibilityLabel("Syncing")
                        .transition(.opacity)
                }
            }
            .onScrollGeometryChange(for: Position.self) { scroll in
                let offset = scroll.contentOffset.y + scroll.contentInsets.top
                return offset < -spinnerHeight ? .pulled : offset > 1 ? .scrolled : .top
            } action: { old, new in
                if old == .scrolled { lastScrolled = .now }
                if new == .pulled {
                    // Flicking back to the top bounces past it too, and that isn't asking to sync.
                    let isPull = !isSyncing && lastScrolled.timeIntervalSinceNow < -0.4
                    withAnimation { isPulled = isPull }
                } else if isPulled {
                    sync()
                    isPulled = false
                }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: isPulled) { _, isPulled in isPulled }
    }

    private func sync() {
        // The list has sprung back to exactly this height, so animating it would make it jump.
        isSyncing = true
        Task {
            // Redrawing the list while it springs back makes it jump, so this lets it settle first.
            try? await Task.sleep(for: .milliseconds(400))
            await store.refresh()
            withAnimation { isSyncing = false }
        }
    }
}

extension View {
    /// Pull down to sync by hand.
    func pullToSync() -> some View {
        modifier(PullToSync())
    }
}
