#if os(watchOS)
    import Foundation
    import Synchronization
    import WatchConnectivity

    /// The watch's side of the link to the iPhone.
    public final class WatchSession: NSObject, WCSessionDelegate, Sendable {
        private let listChanged: @Sendable (ListUpdate) -> Void
        private let activation = Mutex<[CheckedContinuation<Void, Never>]>([])
        private let lastSentAt = Mutex(Date.distantPast)

        /// `listChanged` is called off the main thread, with newer lists only.
        public init(listChanged: @escaping @Sendable (ListUpdate) -> Void) {
            self.listChanged = listChanged
        }

        public func activate() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }

        /// Asks the iPhone for a token, launching KeepFresh there in the background if needed.
        public func fetchAccessToken() async throws -> AccessToken {
            try await activated()

            let request = try JSONEncoder().encode(WatchRequest.accessToken)
            let data: Data = try await withCheckedThrowingContinuation { continuation in
                WCSession.default.sendMessageData(request) { reply in
                    continuation.resume(returning: reply)
                } errorHandler: { _ in
                    continuation.resume(throwing: AccessTokenError.phoneUnavailable)
                }
            }

            guard case let .accessToken(token) = try? JSONDecoder().decode(PhoneReply.self, from: data) else {
                throw AccessTokenError.signedOut
            }
            return token
        }

        /// Tells the iPhone to fetch again, waking KeepFresh there if it can be reached now.
        public func notifyKitchenChanged() {
            guard WCSession.default.activationState == .activated else { return }
            guard WCSession.default.isReachable else {
                queueNotice()
                return
            }
            WCSession.default.sendMessage([WatchNotice.kitchenChanged: true], replyHandler: nil) { [self] _ in
                queueNotice()
            }
        }

        /// Replaces any notice still waiting to be delivered.
        private func queueNotice() {
            WCSession.default.outstandingUserInfoTransfers
                .filter { $0.userInfo[WatchNotice.kitchenChanged] != nil }
                .forEach { $0.cancel() }
            WCSession.default.transferUserInfo([WatchNotice.kitchenChanged: true])
        }

        /// Waits up to 10 seconds for what the iPhone sent while the app was closed.
        public func receivePending() async {
            for _ in 0 ..< 100 {
                let session = WCSession.default
                guard session.activationState != .activated || session.hasContentPending else { return }
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            }
        }

        private func activated() async throws {
            await withCheckedContinuation { continuation in
                let isActivated = activation.withLock { waiting in
                    guard WCSession.default.activationState != .activated else { return true }
                    waiting.append(continuation)
                    return false
                }
                if isActivated {
                    continuation.resume()
                } else {
                    // An earlier attempt may have failed, and nothing else would try again.
                    WCSession.default.activate()
                }
            }
            guard WCSession.default.activationState == .activated else { throw AccessTokenError.phoneUnavailable }
        }

        public func session(_: WCSession, didReceiveMessage message: [String: Any]) {
            receive(message)
        }

        public func session(_: WCSession, didReceiveApplicationContext context: [String: Any]) {
            receive(context)
        }

        public func session(_: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
            receive(userInfo)
        }

        /// The iPhone sends each list in more than one way, so the same one can arrive again.
        private func receive(_ message: [String: Any]) {
            guard let update = ListUpdate(message) else { return }
            let isNew = lastSentAt.withLock { lastSentAt in
                guard update.sentAt > lastSentAt else { return false }
                lastSentAt = update.sentAt
                return true
            }
            if isNew { listChanged(update) }
        }

        public func session(
            _ session: WCSession,
            activationDidCompleteWith _: WCSessionActivationState,
            error _: (any Error)?)
        {
            let waiting = activation.withLock { waiting in
                defer { waiting.removeAll() }
                return waiting
            }
            waiting.forEach { $0.resume() }
            receive(session.receivedApplicationContext)
        }
    }
#endif
