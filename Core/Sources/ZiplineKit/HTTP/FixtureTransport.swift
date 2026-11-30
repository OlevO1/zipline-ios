import Foundation
import Synchronization

/// For tests: records requests, the handler provides the response. Thread-safe.
public final class FixtureTransport: HTTPTransport {
    private let handler: @Sendable (HTTPRequest) throws(ZiplineError) -> HTTPResponse
    private let log = Mutex<[HTTPRequest]>([])

    public init(_ handler: @escaping @Sendable (HTTPRequest) throws(ZiplineError) -> HTTPResponse) {
        self.handler = handler
    }

    public var requests: [HTTPRequest] { log.withLock { $0 } }

    public func send(_ request: HTTPRequest, baseURL: URL, progress: ProgressHandler?) async throws(ZiplineError) -> HTTPResponse {
        log.withLock { $0.append(request) }
        return try handler(request)
    }

    public static func json(_ status: Int, _ body: String, headers: [String: String] = [:]) -> HTTPResponse {
        HTTPResponse(status: status, headers: ["content-type": "application/json"].merging(headers) { $1 }, body: Data(body.utf8))
    }
}
