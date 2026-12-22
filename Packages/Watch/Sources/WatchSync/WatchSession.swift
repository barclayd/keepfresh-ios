#if os(watchOS)
    import Foundation
    import Synchronization
    import WatchConnectivity

    /// The watch's side of the link to the iPhone.
    public final class WatchSession: NSObject, WCSessionDelegate {
        private let activation = Mutex<[CheckedContinuation<Void, Never>]>([])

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

        /// Tells the iPhone to fetch again. Replaces any notice still waiting to be delivered.
        public func notifyKitchenChanged() {
            guard WCSession.default.activationState == .activated else { return }
            WCSession.default.outstandingUserInfoTransfers
                .filter { $0.userInfo[WatchNotice.kitchenChanged] != nil }
                .forEach { $0.cancel() }
            WCSession.default.transferUserInfo([WatchNotice.kitchenChanged: true])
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

        public func session(_: WCSession, activationDidCompleteWith _: WCSessionActivationState, error _: (any Error)?) {
            let waiting = activation.withLock { waiting in
                defer { waiting.removeAll() }
                return waiting
            }
            waiting.forEach { $0.resume() }
        }
    }
#endif
