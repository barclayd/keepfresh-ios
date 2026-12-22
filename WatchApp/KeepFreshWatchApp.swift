import DesignSystem
import Networking
import SwiftUI
import WatchKitchen
import WatchSync
import WatchUI
import WidgetKit

@main
struct KeepFreshWatchApp: App {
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
    }
}
