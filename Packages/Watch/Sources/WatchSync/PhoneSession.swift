#if os(iOS)
    import Foundation
    import Synchronization
    import WatchConnectivity

    /// The iPhone's side of the link to the watch. Activate it in the app's initialiser: a message from the
    /// watch launches the app in the background, where no view ever appears.
    public final class PhoneSession: NSObject, WCSessionDelegate, Sendable {
        /// WatchConnectivity refuses a message over about 64 KB.
        private static let largestMessage = 60000

        private let accessToken: @Sendable () async throws -> AccessToken
        private let kitchenChanged: @Sendable () -> Void
        private let latest = Mutex<ListUpdate?>(nil)
        private let queue = DispatchQueue(label: "WatchSync.PhoneSession")

        public init(
            accessToken: @escaping @Sendable () async throws -> AccessToken,
            kitchenChanged: @escaping @Sendable () -> Void)
        {
            self.accessToken = accessToken
            self.kitchenChanged = kitchenChanged
        }

        public func activate() {
            guard WCSession.isSupported() else { return }
            WCSession.default.delegate = self
            WCSession.default.activate()
        }

        /// Shows the watch the list at once if KeepFresh is open there, or when it next runs.
        public func send(_ update: ListUpdate) {
            latest.withLock { $0 = update }
            sendLatest()
        }

        private func sendLatest() {
            queue.async { [self] in
                guard WCSession.isSupported() else { return }
                let session = WCSession.default
                guard
                    session.activationState == .activated, session.isPaired, session.isWatchAppInstalled,
                    let message = latest.withLock({ $0 })?.message
                else { return }

                let size = (message[ListUpdate.key] as? Data)?.count ?? 0
                if session.isReachable, size <= Self.largestMessage {
                    session.sendMessage(message, replyHandler: nil) { _ in
                        // The context below gets there too, if a little later.
                    }
                }
                try? session.updateApplicationContext(message)
            }
        }

        public func session(
            _: WCSession,
            didReceiveMessageData messageData: Data,
            replyHandler: @escaping (Data) -> Void)
        {
            // WatchConnectivity's reply handler can be called from any thread, but isn't annotated.
            nonisolated(unsafe) let reply = replyHandler
            let accessToken = accessToken
            Task {
                guard (try? JSONDecoder().decode(WatchRequest.self, from: messageData)) == .accessToken else {
                    reply(Data())
                    return
                }
                let answer: PhoneReply = if let token = try? await accessToken() { .accessToken(token) } else { .signedOut }
                reply((try? JSONEncoder().encode(answer)) ?? Data())
            }
        }

        public func session(_: WCSession, didReceiveMessage message: [String: Any]) {
            receive(message)
        }

        public func session(_: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
            receive(userInfo)
        }

        private func receive(_ message: [String: Any]) {
            guard message[WatchNotice.kitchenChanged] != nil else { return }
            kitchenChanged()
        }

        public func session(_: WCSession, activationDidCompleteWith _: WCSessionActivationState, error _: (any Error)?) {
            sendLatest()
        }

        /// The user paired a watch, or installed KeepFresh on it.
        public func sessionWatchStateDidChange(_: WCSession) {
            sendLatest()
        }

        public func sessionDidBecomeInactive(_: WCSession) {}

        public func sessionDidDeactivate(_ session: WCSession) {
            // The user moved to another watch.
            session.activate()
        }
    }
#endif
