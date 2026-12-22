import Authentication
import Foundation
import Observation
import WatchSync

/// Connects the app to KeepFresh on Apple Watch.
@MainActor
@Observable
final class WatchLink {
    static let shared = WatchLink()

    /// Goes up each time the watch saves something, so the app knows to fetch again.
    private(set) var kitchenChanges = 0

    @ObservationIgnored private var session: PhoneSession?

    func activate() {
        guard session == nil else { return }
        let session = PhoneSession(
            accessToken: {
                let (token, expiresAt) = try await Authentication.shared.getAccessTokenWithExpiry()
                return AccessToken(value: token, expiresAt: expiresAt)
            },
            kitchenChanged: {
                Task { @MainActor in WatchLink.shared.kitchenChanges += 1 }
            })
        session.activate()
        self.session = session
    }
}
