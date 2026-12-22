import Foundation

/// A short-lived access token. The refresh token never leaves the iPhone, so the two devices
/// cannot invalidate each other's session.
public struct AccessToken: Codable, Sendable, Equatable {
    public let value: String
    public let expiresAt: Date

    public init(value: String, expiresAt: Date) {
        self.value = value
        self.expiresAt = expiresAt
    }

    func isUsable(at date: Date) -> Bool {
        expiresAt.timeIntervalSince(date) > 60
    }
}

/// What the watch asks the iPhone for.
enum WatchRequest: Codable, Equatable {
    case accessToken
}

/// What the iPhone answers.
enum PhoneReply: Codable, Equatable {
    case accessToken(AccessToken)
    case signedOut
}

/// Queued by the system and delivered when the iPhone app next runs.
enum WatchNotice {
    static let kitchenChanged = "kitchenChanged"
}
