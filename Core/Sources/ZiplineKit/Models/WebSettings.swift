/// The public link routes (`/api/server/settings/web` → `config.files.route`, `config.urls.route`).
/// Depending on server settings they can be e.g. "/i" and "/go", so "/u" must not be hard-coded.
public struct WebSettings: Codable, Sendable, Hashable {
    public var filesRoute: String
    public var urlsRoute: String

    public init(filesRoute: String, urlsRoute: String) {
        self.filesRoute = filesRoute
        self.urlsRoute = urlsRoute
    }
}
