import Foundation

extension ZiplineClient {
    /// The first screen's check: is this a v4 server? No auth.
    public static func probe(_ server: URL, transport: any HTTPTransport, clientInfo: ClientInfo) async throws(ZiplineError) -> ServerPublicConfig {
        let client = ZiplineClient(server: server, token: nil, transport: transport, clientInfo: clientInfo)
        let config: ServerPublicConfig
        do throws(ZiplineError) {
            config = try await client.serverPublic()
        } catch {
            switch error {
            // Not JSON, JSON of a different shape, or 4xx (e.g. 404): this is not Zipline v4.
            case .decoding: throw .notZipline
            case .api(let status, _, _) where (400..<500).contains(status) && status != 429: throw .notZipline
            // Network, 3xx (blocked redirect), 429, 5xx: the server may be Zipline, it just isn't answering properly right now.
            default: throw error
            }
        }
        if config.firstSetup { throw .serverNotSetUp }
        return config
    }

    public func serverPublic() async throws(ZiplineError) -> ServerPublicConfig {
        try await send(HTTPRequest(.get, "/api/server/public"))
    }

    public func webSettings() async throws(ZiplineError) -> WebSettings {
        let response: WebSettingsResponse = try await send(HTTPRequest(.get, "/api/server/settings/web"))
        return WebSettings(filesRoute: response.config.files.route, urlsRoute: response.config.urls.route)
    }

    public func version() async throws(ZiplineError) -> VersionInfo {
        let response: VersionResponse = try await send(HTTPRequest(.get, "/api/version"))
        return VersionInfo(version: response.details.version, latest: response.data?.latest?.tag,
                           isUpstream: response.data?.isUpstream, isLatest: response.data?.isLatest)
    }
}

private struct Route: Decodable, Sendable { let route: String }

private struct WebSettingsResponse: Decodable, Sendable {
    struct Config: Decodable, Sendable { let files: Route; let urls: Route }
    let config: Config
}

private struct VersionResponse: Decodable, Sendable {
    struct Details: Decodable, Sendable { let version: String }
    struct Latest: Decodable, Sendable { let tag: String }
    struct Info: Decodable, Sendable { let isUpstream: Bool?; let isLatest: Bool?; let latest: Latest? }
    let details: Details
    let data: Info?
}
