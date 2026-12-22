import Foundation

public enum AccessTokenError: Error, Equatable {
    /// The iPhone is out of reach, or hasn't got KeepFresh.
    case phoneUnavailable
    /// The iPhone answered, but nobody has opened KeepFresh there yet.
    case signedOut
}

public protocol AccessTokenStorage: Sendable {
    func load() -> AccessToken?
    func save(_ token: AccessToken?)
}

/// Holds one token until just before it expires, and shares a single request between callers.
public actor AccessTokenStore {
    private let storage: any AccessTokenStorage
    private let fetch: @Sendable () async throws -> AccessToken
    private let now: @Sendable () -> Date
    private var token: AccessToken?
    private var request: Task<AccessToken, any Error>?

    public init(
        storage: any AccessTokenStorage,
        now: @escaping @Sendable () -> Date = { Date() },
        fetch: @escaping @Sendable () async throws -> AccessToken)
    {
        self.storage = storage
        self.now = now
        self.fetch = fetch
        token = storage.load()
    }

    public func current() async throws -> String {
        if let token, token.isUsable(at: now()) {
            return token.value
        }
        if let request {
            return try await request.value.value
        }

        let request = Task { try await fetch() }
        self.request = request
        defer { self.request = nil }

        let fresh = try await request.value
        token = fresh
        storage.save(fresh)
        return fresh.value
    }

    /// Call when the server turns a token down, so the next request asks for a new one.
    public func invalidate() {
        token = nil
        storage.save(nil)
    }
}
