#if os(iOS)
    import Foundation
    import WatchConnectivity

    /// Answers the watch from the iPhone. Activate it in the app's initialiser: a message from the
    /// watch launches the app in the background, where no view ever appears.
    public final class PhoneSession: NSObject, WCSessionDelegate {
        private let accessToken: @Sendable () async throws -> AccessToken
        private let kitchenChanged: @Sendable () -> Void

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

        public func session(_: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
            guard userInfo[WatchNotice.kitchenChanged] != nil else { return }
            kitchenChanged()
        }

        public func session(_: WCSession, activationDidCompleteWith _: WCSessionActivationState, error _: (any Error)?) {}

        public func sessionDidBecomeInactive(_: WCSession) {}

        public func sessionDidDeactivate(_ session: WCSession) {
            // The user moved to another watch.
            session.activate()
        }
    }
#endif
