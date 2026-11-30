import Foundation
import XCTest
import ZiplineKit

final class ServerURLTests: XCTestCase {
    private let info = ClientInfo(device: "iPhone", appVersion: "1.2.3")
    private let server = URL(string: "https://h")!

    func testNormalizesVariants() throws {
        let cases = ["zipline.example.com": "https://zipline.example.com",
                     "https://zipline.example.com/": "https://zipline.example.com",
                     "https://zipline.example.com/dashboard/files?x=1#y": "https://zipline.example.com",
                     "http://192.168.1.10:3000": "http://192.168.1.10:3000",
                     " HTTPS://Zip.Example.com ": "https://zip.example.com",
                     "zipline.example.com:8443": "https://zipline.example.com:8443",
                     "192.168.1.10:3000/": "https://192.168.1.10:3000",
                     "http://user:pw@zip.example.com/x": "http://zip.example.com"]
        for (input, expected) in cases {
            XCTAssertEqual(try ServerURL.normalize(input).absoluteString, expected, input)
        }
    }

    func testRejectsBadSchemes() {
        for input in ["ftp://x", "", "   ", "http://", "https://exa mple.com", "https://", "javascript:alert(1)", "https://a_b.com"] {
            XCTAssertThrowsError(try ServerURL.normalize(input), input) { error in
                XCTAssertEqual(error as? ZiplineError, .invalidServerURL, input)
            }
        }
    }

    private func probe(_ response: HTTPResponse) async -> Result<ServerPublicConfig, ZiplineError> {
        let transport = FixtureTransport { _ in response }
        do throws(ZiplineError) {
            return .success(try await ZiplineClient.probe(server, transport: transport, clientInfo: info))
        } catch {
            return .failure(error)
        }
    }

    func testProbeAcceptsV4() async throws {
        let transport = FixtureTransport { _ in FixtureTransport.json(200, try! fixture("server-public")) }
        let config = try await ZiplineClient.probe(server, transport: transport, clientInfo: info)
        XCTAssertEqual(config.chunks.size, "25mb")
        XCTAssertEqual(config.chunks.max, "95mb")
        XCTAssertTrue(config.chunks.enabled)
        XCTAssertFalse(config.mfa.passkeys)
        XCTAssertFalse(config.firstSetup)
        XCTAssertNil(config.files.maxExpiration)
        XCTAssertEqual(transport.requests.first?.path, "/api/server/public")
        XCTAssertEqual(transport.requests.first?.method, .get)
        XCTAssertNil(transport.requests.first?.headers["Authorization"])
        XCTAssertEqual(transport.requests.first?.headers["User-Agent"], "ZiplineiOS/1.2.3")
    }

    func testProbeRejectsNonZipline() async {
        let html = HTTPResponse(status: 200, headers: ["content-type": "text/html"], body: Data("<html></html>".utf8))
        guard case .failure(.notZipline) = await probe(html) else { return XCTFail("html") }
        guard case .failure(.notZipline) = await probe(FixtureTransport.json(404, #"{"message":"Route GET:/api/server/public not found"}"#)) else { return XCTFail("404") }
        guard case .failure(.notZipline) = await probe(FixtureTransport.json(200, #"{"ok":true}"#)) else { return XCTFail("ok:true") }
    }

    func testProbeKeepsNetworkAndServerErrors() async {
        let transport = FixtureTransport { _ throws(ZiplineError) in throw .network("offline") }
        let error = await failure { () async throws(ZiplineError) in try await ZiplineClient.probe(server, transport: transport, clientInfo: info) }
        XCTAssertEqual(error, .network("offline"))
        guard case .failure(.api(status: 502, _, _)) = await probe(HTTPResponse(status: 502)) else { return XCTFail("502") }
        // a blocked (e.g. http → https) redirect doesn't mean it isn't Zipline
        guard case .failure(.api(status: 301, _, _)) = await probe(HTTPResponse(status: 301)) else { return XCTFail("301") }
    }

    func testProbeFirstSetup() async throws {
        guard case .object(var object) = try ZiplineJSON.decoder.decode(JSONValue.self, from: Data(try fixture("server-public").utf8)) else {
            return XCTFail("fixture")
        }
        object["firstSetup"] = .bool(true)
        let body = String(decoding: try ZiplineJSON.encoder.encode(JSONValue.object(object)), as: UTF8.self)
        guard case .failure(.serverNotSetUp) = await probe(FixtureTransport.json(200, body)) else { return XCTFail() }
    }

    func testWebSettingsRoutes() async throws {
        let transport = FixtureTransport { _ in FixtureTransport.json(200, try! fixture("settings-web")) }
        let client = ZiplineClient(server: server, token: "T", transport: transport, clientInfo: info)
        let routes = try await client.webSettings()
        let json = try fixtureJSON("settings-web")["config"]
        XCTAssertEqual(routes, WebSettings(filesRoute: try XCTUnwrap(json?["files"]?["route"]?.stringValue),
                                           urlsRoute: try XCTUnwrap(json?["urls"]?["route"]?.stringValue)))
        XCTAssertEqual(transport.requests.first?.path, "/api/server/settings/web")
    }

    func testServerPublicAndVersion() async throws {
        let transport = FixtureTransport { request in
            FixtureTransport.json(200, try! fixture(request.path == "/api/version" ? "version" : "server-public"))
        }
        let client = ZiplineClient(server: server, token: "T", transport: transport, clientInfo: info)
        let config = try await client.serverPublic()
        XCTAssertEqual(config.files.maxFileSize, "200000mb")
        let version = try await client.version()
        let json = try fixtureJSON("version")
        XCTAssertEqual(version, VersionInfo(version: try XCTUnwrap(json["details"]?["version"]?.stringValue),
                                            latest: json["data"]?["latest"]?["tag"]?.stringValue,
                                            isUpstream: json["data"]?["isUpstream"]?.boolValue, isLatest: json["data"]?["isLatest"]?.boolValue))
        XCTAssertEqual(transport.requests.map(\.path), ["/api/server/public", "/api/version"])
    }
}
