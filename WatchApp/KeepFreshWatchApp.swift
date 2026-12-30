import DesignSystem
import Models
import Networking
import SwiftUI
import UserNotifications
import WatchKit
import WatchKitchen
import WatchSync
import WatchUI
import WidgetKit

@main
struct KeepFreshWatchApp: App {
    private static let refreshTask = "refresh"

    private let session: WatchSession

    @Environment(\.scenePhase) private var scenePhase
    @State private var store: KitchenStore
    @State private var notifications: NotificationInbox

    init() {
        FontRegistration.registerFonts()

        let notifications = NotificationInbox()
        UNUserNotificationCenter.current().delegate = notifications
        _notifications = State(initialValue: notifications)

        // The iPhone may have sent a list before there's a store to show it.
        let (updates, continuation) = AsyncStream<ListUpdate>.makeStream()
        let session = WatchSession { continuation.yield($0) }
        session.activate()
        self.session = session

        let tokens = AccessTokenStore(storage: KeychainTokenStorage()) { try await session.fetchAccessToken() }

        let store = KitchenStore(
            api: KeepFreshAPI(accessToken: { try await tokens.current() }),
            file: .shared(),
            invalidateToken: { await tokens.invalidate() },
            didSend: { session.notifyKitchenChanged() },
            didSave: {
                WidgetCenter.shared.reloadAllTimelines()
                WidgetCenter.shared.invalidateRelevance(ofKind: WidgetKind.shoppingNow)
            })
        _store = State(initialValue: store)

        Task {
            for await update in updates {
                store.receive(update)
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            KeepFreshWatchView(store: store, notifications: notifications)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { scheduleRefresh() }
        }
        .backgroundTask(.appRefresh(Self.refreshTask)) {
            await scheduleRefresh()
            await store.refresh()
        }
        .backgroundTask(.watchConnectivity) {
            await session.receivePending()
            await store.catchUp()
        }

        ExpiryNotifications(status: .unopened)
        ExpiryNotifications(status: .opened)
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
