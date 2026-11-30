import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The Zipline API client: server address, token and transport. All endpoints are extensions of this.
public final class ZiplineClient: Sendable {
    public let server: URL
    private let token: String?
    private let transport: any HTTPTransport
    private let clientInfo: ClientInfo
    private let onUnauthorized: @Sendable () -> Void

    public init(server: URL, token: String?, transport: any HTTPTransport, clientInfo: ClientInfo,
                onUnauthorized: @escaping @Sendable () -> Void = {}) {
        self.server = server
        self.token = token
        self.transport = transport
        self.clientInfo = clientInfo
        self.onUnauthorized = onUnauthorized
    }

    /// 2xx → decoded T. Anything else → ZiplineError.api (from the server's error body). On isUnauthorized, onUnauthorized is called first.
    public func send<T: Decodable & Sendable>(_ request: HTTPRequest, as type: T.Type = T.self,
                                              progress: ProgressHandler? = nil) async throws(ZiplineError) -> T {
        let response = try await send(request, progress: progress)
        do {
            return try ZiplineJSON.decoder.decode(T.self, from: response.body)
        } catch {
            throw .decoding("\(T.self): \(error)")
        }
    }

    public func send(_ request: HTTPRequest, progress: ProgressHandler? = nil) async throws(ZiplineError) -> HTTPResponse {
        let response = try await transport.send(authorized(request), baseURL: server, progress: progress)
        guard (200..<300).contains(response.status) else {
            let error = Self.apiError(response)
            if error.isUnauthorized { onUnauthorized() }
            throw error
        }
        return response
    }

    /// base + query + Authorization + x-zipline-client + UA (for image loading and AVPlayer).
    public func urlRequest(_ request: HTTPRequest) -> URLRequest {
        authorized(request).urlRequest(baseURL: server)
    }

    /// "/u/x.png" → https://host/u/x.png; `domain` (e.g. "img.x.com") overrides the host; absolute URLs are left unchanged.
    public func absoluteURL(_ pathOrURL: String, domain: String? = nil) -> URL {
        if let url = URL(string: pathOrURL), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" {
            return url
        }
        let base: String
        if let domain, !domain.isEmpty {
            base = domain.contains("://") ? domain : "https://\(domain)"
        } else {
            base = server.absoluteString
        }
        let path = pathOrURL.hasPrefix("/") ? pathOrURL : "/\(pathOrURL)"
        let joined = (base.hasSuffix("/") ? String(base.dropLast()) : base) + path
        if let url = URL(string: joined) { return url }
        let encoded = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
        return URL(string: (base.hasSuffix("/") ? String(base.dropLast()) : base) + encoded) ?? server
    }

    private func authorized(_ request: HTTPRequest) -> HTTPRequest {
        var request = request
        if let token { request.headers["Authorization"] = token }
        request.headers["x-zipline-client"] = clientInfo.headerValue
        request.headers["User-Agent"] = clientInfo.userAgent
        if case .json = request.body, request.headers["Content-Type"] == nil {
            request.headers["Content-Type"] = "application/json"
        }
        return request
    }

    private struct ErrorBody: Decodable {
        let error: String?
        let code: Int?
    }

    /// A non-2xx response → `.api` (from the server's error body; for a non-JSON body `code: nil`, `message: ""`).
    public static func apiError(_ response: HTTPResponse) -> ZiplineError {
        let body = try? ZiplineJSON.decoder.decode(ErrorBody.self, from: response.body)
        return .api(status: response.status, code: body?.code, message: body?.error ?? "")
    }
}
