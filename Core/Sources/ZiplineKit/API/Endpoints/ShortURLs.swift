import Foundation

extension ZiplineClient {
    /// With an empty `query`, all links.
    public func shortURLs(field: ShortURLSearchField = .destination, query: String? = nil) async throws(ZiplineError) -> [ShortURL] {
        var items: [URLQueryItem] = []
        if let text = query?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            items = [URLQueryItem(name: "searchField", value: field.rawValue), URLQueryItem(name: "searchQuery", value: text)]
        }
        return try await send(HTTPRequest(.get, "/api/user/urls", query: items))
    }

    /// Max views, password and domain are sent as headers (`user/urls/index.ts`).
    public func createShortURL(_ request: ShortURLRequest) async throws(ZiplineError) -> ShortURL {
        var headers: [String: String] = [:]
        if let maxViews = request.maxViews { headers["x-zipline-max-views"] = String(maxViews) }
        if let password = request.password, !password.isEmpty { headers["x-zipline-password"] = password }
        if let domain = request.domain, !domain.isEmpty { headers["x-zipline-domain"] = domain }
        let body = NewShortURL(destination: request.destination.absoluteString, vanity: request.vanity, enabled: request.enabled)
        return try await send(.json(.post, "/api/user/urls", body, headers: headers))
    }

    public func updateShortURL(id: String, _ patch: ShortURLPatch) async throws(ZiplineError) -> ShortURL {
        try await send(.json(.patch, "/api/user/urls/\(id)", patch))
    }

    public func deleteShortURL(id: String) async throws(ZiplineError) {
        _ = try await send(HTTPRequest(.delete, "/api/user/urls/\(id)"))
    }

    /// The server's `url`, or `<server><urlsRoute>/<vanity ?? code>`.
    public func publicURL(for url: ShortURL, routes: WebSettings?) -> URL {
        absoluteURL(url.url ?? "\(routes?.urlsRoute ?? "/go")/\(url.vanity ?? url.code)")
    }
}

private struct NewShortURL: Encodable, Sendable {
    var destination: String
    var vanity: String?
    var enabled: Bool
}
