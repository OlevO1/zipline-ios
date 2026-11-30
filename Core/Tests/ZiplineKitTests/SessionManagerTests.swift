import Foundation
import Synchronization
import XCTest
import ZiplineKit

/// In-memory store instead of the Keychain.
private final class MemoryStore: CredentialPersisting {
    private let stored: Mutex<Credentials?>
    let failsToSave = Mutex(false)

    init(_ credentials: Credentials? = nil) { stored = Mutex(credentials) }

    func load() -> Credentials? { stored.withLock { $0 } }

    func save(_ credentials: Credentials) throws(ZiplineError) {
        if failsToSave.withLock({ $0 }) { throw .decoding("keychain") }
        stored.withLock { $0 = credentials }
    }

    func delete() { stored.withLock { $0 = nil } }
}

@MainActor
final class SessionManagerTests: XCTestCase {
    private let credentials = AuthFixture.credentials
    private var signOuts = 0

    /// `/api/server/public` from the fixture, every other request gets the given response.
    private func transport(other: HTTPResponse = FixtureTransport.json(200, "{}")) throws -> FixtureTransport {
        let config = FixtureTransport.json(200, try fixture("server-public"))
        return FixtureTransport { $0.path == "/api/server/public" ? config : other }
    }

    private func session(_ store: MemoryStore, _ transport: FixtureTransport) -> SessionManager {
        SessionManager(store: store, transport: transport, clientInfo: AuthFixture.clientInfo) { [weak self] in
            self?.signOuts += 1
        }
    }

    private let unauthorized = FixtureTransport.json(401, #"{"error":"Invalid token","code":2001,"statusCode":401}"#)

    /// Waits until the condition holds (the 401 hook runs in a MainActor task).
    private func wait(until condition: () -> Bool) async throws {
        for _ in 0..<400 where !condition() {
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    func testRestoreLoadsCredentials() async throws {
        let transport = try transport()
        let session = session(MemoryStore(credentials), transport)

        await session.restore()

        XCTAssertEqual(session.credentials, credentials)
        XCTAssertEqual(session.client?.server, credentials.server)
        XCTAssertNotNil(session.serverConfig)
        XCTAssertNil(session.signOutMessage)
        _ = try await session.client?.send(HTTPRequest(.get, "/api/user"))
        XCTAssertEqual(transport.requests.last?.header("Authorization"), "T")
    }

    /// The share extension doesn't wait for the server config: the login is restored synchronously, with no request.
    func testRestoreCredentialsDoesNotWaitForConfig() throws {
        let transport = try transport()
        let session = session(MemoryStore(credentials), transport)

        XCTAssertTrue(session.restoreCredentials())
        XCTAssertEqual(session.credentials, credentials)
        XCTAssertNotNil(session.client)
        XCTAssertNil(session.serverConfig)
        XCTAssertEqual(transport.requests.count, 0)
        XCTAssertFalse(session.restoreCredentials(), "already signed in: does not sign in again")
    }

    func testRestoreWithoutCredentialsStaysSignedOut() async throws {
        let transport = try transport()
        let session = session(MemoryStore(), transport)

        await session.restore()

        XCTAssertNil(session.credentials)
        XCTAssertNil(session.client)
        XCTAssertEqual(transport.requests.count, 0)
    }

    func testRestoreOfflineStaysSignedIn() async {
        let offline = FixtureTransport { _ throws(ZiplineError) in throw .network("offline") }
        let session = session(MemoryStore(credentials), offline)

        await session.restore()

        XCTAssertEqual(session.credentials, credentials)
        XCTAssertNotNil(session.client)
        XCTAssertNil(session.serverConfig)
        XCTAssertNil(session.signOutMessage)
        XCTAssertEqual(signOuts, 0)
    }

    /// After an offline start the config can be loaded later too (otherwise there's no chunking limit for the whole session).
    func testReloadServerConfigAfterOfflineStart() async throws {
        let online = Counter()                                  // 0 = offline
        let config = FixtureTransport.json(200, try fixture("server-public"))
        let transport = FixtureTransport { _ throws(ZiplineError) in
            guard online.value > 0 else { throw .network("offline") }
            return config
        }
        let session = session(MemoryStore(credentials), transport)
        await session.restore()
        XCTAssertNil(session.serverConfig)

        await session.reloadServerConfig()                    // still offline: stays nil, no sign-out
        XCTAssertNil(session.serverConfig)
        XCTAssertNotNil(session.credentials)

        online.increment()
        await session.reloadServerConfig()
        XCTAssertEqual(session.serverConfig?.chunks.size, "25mb")
    }

    func testUnauthorizedSignsOutOnceAndClearsStore() async throws {
        let store = MemoryStore(credentials)
        let session = session(store, try transport(other: unauthorized))
        await session.restore()
        let client = try XCTUnwrap(session.client)

        async let first = try? client.send(HTTPRequest(.get, "/api/user"))
        async let second = try? client.send(HTTPRequest(.get, "/api/user/files"))
        _ = await (first, second)
        try await wait { session.credentials == nil }
        try await Task.sleep(for: .milliseconds(30))

        XCTAssertNil(session.credentials)
        XCTAssertNil(session.client)
        XCTAssertNil(session.serverConfig)
        XCTAssertNil(store.load())
        XCTAssertEqual(session.signOutMessage, SessionManager.expiredMessage)
        XCTAssertEqual(signOuts, 1)
    }

    /// After a token swap, a 401 from a request still in flight with the old token doesn't sign out the new session.
    func testStaleUnauthorizedDoesNotSignOutNewSession() async throws {
        let store = MemoryStore(credentials)
        let session = session(store, try transport(other: unauthorized))
        await session.restore()
        let oldClient = try XCTUnwrap(session.client)

        try session.replaceToken("N")
        _ = try? await oldClient.send(HTTPRequest(.get, "/api/user"))
        try await Task.sleep(for: .milliseconds(50))

        XCTAssertEqual(session.credentials?.token, "N")
        XCTAssertNotNil(session.client)
        XCTAssertEqual(signOuts, 0)
    }

    func testSignInPersists() async throws {
        let store = MemoryStore()
        let session = session(store, try transport())

        try await session.signIn(credentials)

        XCTAssertEqual(store.load(), credentials)
        XCTAssertEqual(session.credentials, credentials)
        XCTAssertEqual(session.client?.server, credentials.server)
        XCTAssertNotNil(session.serverConfig)
    }

    func testSignInClearsExpiredMessage() async throws {
        let session = session(MemoryStore(credentials), try transport())
        await session.restore()
        session.signOut(message: SessionManager.expiredMessage)

        try await session.signIn(credentials)

        XCTAssertNil(session.signOutMessage)
    }

    /// If the Keychain didn't save, the user mustn't believe they signed in (the next launch would drop it anyway).
    func testSignInFailsWhenStoreFails() async throws {
        let store = MemoryStore()
        store.failsToSave.withLock { $0 = true }
        let session = session(store, try transport())

        do {
            try await session.signIn(credentials)
            XCTFail("did not throw")
        } catch {}

        XCTAssertNil(session.credentials)
        XCTAssertNil(session.client)
    }

    /// Only the new token is alive on the server now: a failed save must not discard it.
    func testReplaceTokenKeepsNewTokenWhenSaveFails() async throws {
        let store = MemoryStore(credentials)
        let session = session(store, try transport())
        await session.restore()
        store.failsToSave.withLock { $0 = true }

        XCTAssertThrowsError(try session.replaceToken("N"))
        XCTAssertEqual(session.credentials?.token, "N")
        XCTAssertNotNil(session.client)
    }

    func testReplaceTokenPersists() async throws {
        let store = MemoryStore(credentials)
        let transport = try transport()
        let session = session(store, transport)
        await session.restore()

        try session.replaceToken("N")

        XCTAssertEqual(store.load()?.token, "N")
        XCTAssertEqual(session.credentials?.token, "N")
        XCTAssertNotNil(session.serverConfig)
        _ = try await session.client?.send(HTTPRequest(.get, "/api/user"))
        XCTAssertEqual(transport.requests.last?.header("Authorization"), "N")
    }

    func testUpdateUsernamePersists() async throws {
        let store = MemoryStore(credentials)
        let transport = try transport()
        let session = session(store, transport)
        await session.restore()
        let client = session.client

        try session.updateUsername("new-name")

        XCTAssertEqual(store.load()?.username, "new-name")
        XCTAssertEqual(session.credentials?.username, "new-name")
        XCTAssertTrue(session.client === client)
    }

    func testRestoreWithoutLoginPurgesLocalData() async throws {
        let session = session(MemoryStore(nil), try transport())

        await session.restore()

        XCTAssertNil(session.credentials)
        XCTAssertEqual(signOuts, 1)
    }

    func testSignOutClearsEverything() async throws {
        let store = MemoryStore(credentials)
        let session = session(store, try transport())
        await session.restore()

        session.signOut()

        XCTAssertNil(session.credentials)
        XCTAssertNil(session.client)
        XCTAssertNil(session.serverConfig)
        XCTAssertNil(session.signOutMessage)
        XCTAssertNil(store.load())
        XCTAssertEqual(signOuts, 1)
    }

    func testSignOutTwiceRunsHookOnce() async throws {
        let session = session(MemoryStore(credentials), try transport())
        await session.restore()

        session.signOut()
        session.signOut()

        XCTAssertEqual(signOuts, 1)
    }

    /// Until restore() has run, signing out must not delete the saved login.
    func testSignOutBeforeRestoreKeepsStore() throws {
        let store = MemoryStore(credentials)
        let session = session(store, try transport())

        session.signOut()

        XCTAssertEqual(store.load(), credentials)
        XCTAssertEqual(signOuts, 0)
    }

    func testAuthServiceUsesSessionTransport() async throws {
        let transport = AuthFixture.transport(AuthFixture.exchange)
        let session = session(MemoryStore(), transport)

        let result = try await session.authService(for: AuthFixture.server).credentials(pastedToken: "T")

        XCTAssertEqual(result, credentials)
    }
}
