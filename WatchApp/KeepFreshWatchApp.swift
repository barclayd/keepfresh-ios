import DesignSystem
import Networking
import SwiftUI
import WatchKit
import WatchKitchen
import WatchSync
import WatchUI
import WidgetKit

@main
struct KeepFreshWatchApp: App {
    private static let refreshTask = "refresh"

    @Environment(\.scenePhase) private var scenePhase
    @State private var store: KitchenStore

    init() {
        FontRegistration.registerFonts()

        let session = WatchSession()
        session.activate()

        let tokens = AccessTokenStore(storage: KeychainTokenStorage()) { try await session.fetchAccessToken() }

        _store = State(initialValue: KitchenStore(
            api: KeepFreshAPI(accessToken: { try await tokens.current() }),
            file: .shared(),
            invalidateToken: { await tokens.invalidate() },
            didSend: { session.notifyKitchenChanged() },
            didSave: {
                WidgetCenter.shared.reloadAllTimelines()
                WidgetCenter.shared.invalidateRelevance(ofKind: WidgetKind.shoppingNow)
            }))
    }

    var body: some Scene {
        WindowGroup {
            KeepFreshWatchView(store: store)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { scheduleRefresh() }
        }
        .backgroundTask(.appRefresh(Self.refreshTask)) {
            await scheduleRefresh()
            await store.refresh()
        }
    }

    /// Keeps widgets up to date, and sends anything that was done without a connection, while the app is closed.
    private func scheduleRefresh() {
        let minutes: Double = store.kitchen.hasUnsentChanges ? 15 : 60
        WKApplication.shared().scheduleBackgroundRefresh(
            withPreferredDate: Date(timeIntervalSinceNow: minutes * 60),
            userInfo: Self.refreshTask as NSString)
        { _ in
            // It's asked for again each time the app closes.
        }
    }
}
