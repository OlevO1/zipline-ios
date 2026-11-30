import Foundation

public protocol HTTPTransport: Sendable {
    /// Throws only on network errors (.network / .cancelled). A non-2xx status is NOT an error at this level.
    func send(_ request: HTTPRequest, baseURL: URL, progress: ProgressHandler?) async throws(ZiplineError) -> HTTPResponse
}
