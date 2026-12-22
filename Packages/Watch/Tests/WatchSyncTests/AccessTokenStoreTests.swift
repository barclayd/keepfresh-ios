import Foundation
import Synchronization
import Testing
@testable import WatchSync

@Suite("Access token store")
struct AccessTokenStoreTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func token(_ value: String, lasting seconds: TimeInterval = 3600) -> AccessToken {
        AccessToken(value: value, expiresAt: now.addingTimeInterval(seconds))
    }

    @Test("Reuses a token that is still good")
    func reusesATokenThatIsStillGood() async throws {
        let phone = FakePhone([token("one"), token("two")])
        let store = AccessTokenStore(storage: MemoryStorage(), now: { now }, fetch: phone.fetch)

        #expect(try await store.current() == "one")
        #expect(try await store.current() == "one")
        #expect(phone.requests == 1)
    }

    @Test("Asks again when the token is about to expire")
    func asksAgainWhenTheTokenIsAboutToExpire() async throws {
        let storage = MemoryStorage(token("old", lasting: 30))
        let store = AccessTokenStore(storage: storage, now: { now }, fetch: FakePhone([token("new")]).fetch)

        #expect(try await store.current() == "new")
        #expect(storage.load()?.value == "new")
    }

    @Test("Starts with the token saved last time")
    func startsWithTheTokenSavedLastTime() async throws {
        let phone = FakePhone([])
        let store = AccessTokenStore(storage: MemoryStorage(token("saved")), now: { now }, fetch: phone.fetch)

        #expect(try await store.current() == "saved")
        #expect(phone.requests == 0)
    }

    @Test("Shares one request between callers")
    func sharesOneRequestBetweenCallers() async throws {
        let phone = FakePhone([token("one"), token("two")], delay: .milliseconds(50))
        let store = AccessTokenStore(storage: MemoryStorage(), now: { now }, fetch: phone.fetch)

        async let first = store.current()
        async let second = store.current()
        #expect(try await [first, second] == ["one", "one"])
        #expect(phone.requests == 1)
    }

    @Test("Forgets a token the server turned down")
    func forgetsATokenTheServerTurnedDown() async throws {
        let storage = MemoryStorage(token("rejected"))
        let store = AccessTokenStore(storage: storage, now: { now }, fetch: FakePhone([token("fresh")]).fetch)

        await store.invalidate()
        #expect(storage.load() == nil)
        #expect(try await store.current() == "fresh")
    }

    @Test("Can try again after the phone was out of reach")
    func canTryAgainAfterThePhoneWasOutOfReach() async throws {
        let phone = FakePhone([token("one")], failures: 1)
        let store = AccessTokenStore(storage: MemoryStorage(), now: { now }, fetch: phone.fetch)

        await #expect(throws: AccessTokenError.phoneUnavailable) { try await store.current() }
        #expect(try await store.current() == "one")
    }
}

private final class MemoryStorage: AccessTokenStorage {
    private let token: Mutex<AccessToken?>

    init(_ token: AccessToken? = nil) {
        self.token = Mutex(token)
    }

    func load() -> AccessToken? {
        token.withLock { $0 }
    }

    func save(_ token: AccessToken?) {
        self.token.withLock { $0 = token }
    }
}

private final class FakePhone: Sendable {
    private struct State {
        var tokens: [AccessToken]
        var failures: Int
        var requests = 0
    }

    private let state: Mutex<State>
    private let delay: Duration

    init(_ tokens: [AccessToken], failures: Int = 0, delay: Duration = .zero) {
        state = Mutex(State(tokens: tokens, failures: failures))
        self.delay = delay
    }

    var requests: Int {
        state.withLock(\.requests)
    }

    @Sendable func fetch() async throws -> AccessToken {
        try await Task.sleep(for: delay)
        return try state.withLock { state in
            state.requests += 1
            if state.failures > 0 {
                state.failures -= 1
                throw AccessTokenError.phoneUnavailable
            }
            guard !state.tokens.isEmpty else { throw AccessTokenError.signedOut }
            return state.tokens.removeFirst()
        }
    }
}
