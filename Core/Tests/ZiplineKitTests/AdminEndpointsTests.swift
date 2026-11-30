import Foundation
import XCTest
import ZiplineKit

final class AdminEndpointsTests: EndpointTestCase {
    private let limitedUser = #"{"id":"I","username":"u","role":"ADMIN","createdAt":"2026-11-29T18:20:00.000Z","updatedAt":"2026-11-29T18:20:00.000Z","view":{},"avatar":null,"quota":null}"#

    func testUsers() async throws {
        let (client, transport) = makeClient { [limitedUser] request in
            FixtureTransport.json(200, request.method == .get ? "[\(limitedUser)]" : limitedUser)
        }
        do { let users = try await client.users(); XCTAssertEqual(users.map(\.role), [.admin]) }
        assertRequest(transport.requests.last, .get, "/api/users")
        _ = try await client.createUser(username: "u", password: "p", role: .admin)
        assertRequest(transport.requests.last, .post, "/api/users", body: #"{"username":"u","password":"p","role":"ADMIN"}"#)
        let quota = json(#"{"filesType":"BY_BYTES","maxBytes":"10gb","maxFiles":null}"#)
        _ = try await client.updateUser(id: "I", AdminUserPatch(username: "v", role: .user, quota: quota))
        assertRequest(transport.requests.last, .patch, "/api/users/I",
                      body: #"{"username":"v","role":"USER","quota":{"filesType":"BY_BYTES","maxBytes":"10gb","maxFiles":null}}"#)
        try await client.deleteUser(id: "I", deleteFiles: true)
        assertRequest(transport.requests.last, .delete, "/api/users/I", body: #"{"delete":true}"#)
        try await client.deleteUser(id: "I", deleteFiles: false)
        assertRequest(transport.requests.last, .delete, "/api/users/I", body: #"{"delete":false}"#)
    }

    func testInvites() async throws {
        let (client, transport) = makeClient { request in
            FixtureTransport.json(200, request.method == .get ? "[\(try! fixture("invite"))]" : try! fixture("invite"))
        }
        do { let invites = try await client.invites(); XCTAssertEqual(invites.map(\.code), ["abc123"]) }
        assertRequest(transport.requests.last, .get, "/api/auth/invites")
        _ = try await client.createInvite(expiresAt: "7d", maxUses: 3)
        assertRequest(transport.requests.last, .post, "/api/auth/invites", body: #"{"expiresAt":"7d","maxUses":3}"#)
        _ = try await client.createInvite(expiresAt: "never", maxUses: nil)
        assertRequest(transport.requests.last, .post, "/api/auth/invites", body: #"{"expiresAt":"never"}"#)
        try await client.deleteInvite(id: "I")
        assertRequest(transport.requests.last, .delete, "/api/auth/invites/I")
    }

    func testInviteURL() {
        let (client, _) = makeClient()
        XCTAssertEqual(client.inviteURL(code: "abc").absoluteString, "https://h/invite/abc")
    }

    func testServerSettings() async throws {
        let response = #"{"settings":{"coreReturnHttpsUrls":false,"chunksEnabled":true},"tampered":[]}"#
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, response) }
        do { let settings = try await client.serverSettings(); XCTAssertEqual(settings["chunksEnabled"], .bool(true)) }
        assertRequest(transport.requests.last, .get, "/api/server/settings")
    }

    func testServerSettingsPatch() async throws {
        let (client, transport) = makeClient { _ in
            FixtureTransport.json(200, #"{"settings":{"coreReturnHttpsUrls":true,"chunksEnabled":true},"tampered":["coreReturnHttpsUrls"]}"#)
        }
        let updated = try await client.updateServerSettings(["coreReturnHttpsUrls": .bool(true), "filesRoute": .string("/i")])
        XCTAssertEqual(updated["coreReturnHttpsUrls"], .bool(true))
        assertRequest(transport.requests.last, .patch, "/api/server/settings", body: #"{"coreReturnHttpsUrls":true,"filesRoute":"/i"}"#)
    }

    func testMaintenance() async throws {
        let (client, transport) = makeClient { request in
            FixtureTransport.json(200, request.method == .get ? #"{"files":[{"id":"Z","name":"empty.png"}]}"# : #"{"status":"ok"}"#)
        }
        try await client.clearTempFiles()
        assertRequest(transport.requests.last, .delete, "/api/server/clear_temp")
        do { let zeros = try await client.zeroByteFiles(); XCTAssertEqual(zeros, [ZeroByteFile(id: "Z", name: "empty.png")]) }
        assertRequest(transport.requests.last, .get, "/api/server/clear_zeros")
        try await client.deleteZeroByteFiles()
        assertRequest(transport.requests.last, .delete, "/api/server/clear_zeros")
        try await client.requerySizes()
        assertRequest(transport.requests.last, .post, "/api/server/requery_size", body: #"{"forceDelete":false,"forceUpdate":false}"#)
        try await client.generateThumbnails(rerun: true)
        assertRequest(transport.requests.last, .post, "/api/server/thumbnails", body: #"{"rerun":true}"#)
    }

    func testServerStats() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, #"{"data":[],"total":{}}"#) }
        let from = Date(timeIntervalSince1970: 1_795_976_400)
        _ = try await client.serverStats(from: from, to: from.addingTimeInterval(86_400), all: false)
        assertRequest(transport.requests.last, .get, "/api/stats",
                      query: ["from=2026-11-29T18:20:00Z", "to=2026-11-30T18:20:00Z", "all=false"])
        _ = try await client.serverStats(from: nil, to: nil, all: true)
        assertRequest(transport.requests.last, .get, "/api/stats", query: ["all=true"])
    }

    func testServerStatus() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, #"{"datasource":{"type":"local"},"storage":{"used":1}}"#) }
        do { let status = try await client.serverStatus(); XCTAssertEqual(status["datasource"]?["type"], .string("local")) }
        assertRequest(transport.requests.last, .get, "/api/server/status")
    }
}
