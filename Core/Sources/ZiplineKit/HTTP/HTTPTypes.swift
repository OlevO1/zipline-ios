import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum HTTPMethod: String, Sendable {
    case get = "GET", post = "POST", put = "PUT", patch = "PATCH", delete = "DELETE"
}

public enum HTTPBody: Sendable, Equatable {
    case empty
    case json(Data)
    /// The body is streamed from a file (upload); it is never loaded into memory at once.
    case file(URL, contentType: String)
}

public typealias ProgressHandler = @Sendable (_ sent: Int64, _ total: Int64) -> Void

public struct HTTPRequest: Sendable, Equatable {
    public var method: HTTPMethod
    public var path: String
    public var query: [URLQueryItem]
    public var headers: [String: String]
    public var body: HTTPBody
    public var timeout: TimeInterval

    public init(_ method: HTTPMethod, _ path: String, query: [URLQueryItem] = [], headers: [String: String] = [:],
                body: HTTPBody = .empty, timeout: TimeInterval = 30) {
        self.method = method
        self.path = path
        self.query = query
        self.headers = headers
        self.body = body
        self.timeout = timeout
    }

    public static func json(_ method: HTTPMethod, _ path: String, _ body: some Encodable & Sendable,
                            headers: [String: String] = [:]) throws(ZiplineError) -> HTTPRequest {
        do {
            return HTTPRequest(method, path, headers: headers, body: .json(try ZiplineJSON.encoder.encode(body)))
        } catch {
            throw .decoding("Couldn't encode the request: \(error)")
        }
    }

    /// The full `URLRequest` with server address, query, headers and JSON body.
    /// A `.file` body is not included: the transport streams it (`upload(for:fromFile:)`).
    public func urlRequest(baseURL: URL) -> URLRequest {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) ?? URLComponents()
        components.path = path
        if !query.isEmpty {
            components.queryItems = query
            // URLComponents doesn't encode "+", but the server would read it as a space.
            components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        var request = URLRequest(url: components.url ?? baseURL, timeoutInterval: timeout)
        request.httpMethod = method.rawValue
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        if case .json(let data) = body { request.httpBody = data }
        return request
    }
}

public struct HTTPResponse: Sendable, Equatable {
    public let status: Int
    /// Lowercased keys; multiple Set-Cookie values joined with "\n".
    public let headers: [String: String]
    public let body: Data

    public init(status: Int, headers: [String: String] = [:], body: Data = Data()) {
        self.status = status
        self.headers = Dictionary(headers.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { "\($0)\n\($1)" })
        self.body = body
    }
}
