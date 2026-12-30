import Authentication
import Foundation
import Models
import Networking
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
    @ObservationIgnored private var items: [ShoppingItem] = []
    @ObservationIgnored private var sent = SentList()
    @ObservationIgnored private var hasSaved = false
    @ObservationIgnored private var sending: Task<Void, Never>?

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

        NotificationCenter.default.addObserver(forName: .kitchenSaved, object: nil, queue: nil) { _ in
            Task { @MainActor in WatchLink.shared.kitchenSaved() }
        }
    }

    /// Shows the watch the new list, if anything it shows has changed.
    func listChanged(_ items: [ShoppingItem]) {
        self.items = items
        sendSoon()
    }

    /// Sent even if the list is the same, as the watch then fetches the rest of the kitchen.
    private func kitchenSaved() {
        hasSaved = true
        sendSoon()
    }

    /// Waits a moment, as saving one item can change the list several times.
    private func sendSoon() {
        guard sending == nil else { return }
        sending = Task {
            try? await Task.sleep(for: .milliseconds(100))
            sending = nil
            let update = hasSaved ? sent.updateAnyway(to: items) : sent.update(to: items)
            hasSaved = false
            if let update { session?.send(update) }
        }
    }
}
