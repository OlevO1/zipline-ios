import Foundation
import os
import ZiplineKit

/// The production transport. Stores no cookies (AuthService handles them itself) and streams a `.file` body
/// from the file (`upload(for:fromFile:)`), so memory stays flat.
public final class URLSessionTransport: HTTPTransport {
    public static let shared = URLSessionTransport()

    private let session: URLSession

    private init() {
        // Cookie- and cache-free, and no redirect to another origin (the token would follow it).
        session = RedirectGuard.makeSession()
    }

    public func send(_ request: HTTPRequest, baseURL: URL, progress: ProgressHandler?) async throws(ZiplineError) -> HTTPResponse {
        var urlRequest = request.urlRequest(baseURL: baseURL)
        let started = ContinuousClock.now
        do {
            let (data, response): (Data, URLResponse)
            if case .file(let fileURL, let contentType) = request.body {
                if urlRequest.value(forHTTPHeaderField: "Content-Type") == nil {
                    urlRequest.setValue(contentType, forHTTPHeaderField: "Content-Type")
                }
                let delegate = progress.map(UploadProgressDelegate.init)
                (data, response) = try await session.upload(for: urlRequest, fromFile: fileURL, delegate: delegate)
            } else {
                (data, response) = try await Self.limitedData(session, urlRequest, limit: DownloadSizeLimit.apiResponse)
            }
            guard let http = response as? HTTPURLResponse else { throw ZiplineError.network("Not an HTTP response") }
            var headers: [String: String] = [:]
            for (key, value) in http.allHeaderFields {
                guard let key = key as? String else { continue }
                headers[key.lowercased()] = value as? String ?? "\(value)"
            }
            let level: OSLogType = http.statusCode < 400 ? .info : http.statusCode < 500 ? .default : .error
            Self.log(request, "\(http.statusCode)", level: level, since: started)
            return HTTPResponse(status: http.statusCode, headers: headers, body: data)
        } catch {
            let mapped = Self.mapped(error)
            Self.log(request, "\(mapped)", level: mapped == .cancelled ? .debug : .error, since: started)
            throw mapped
        }
    }

    /// Like `data(for:)`, but stops reading once the body passes `limit`: a broken or malicious server can't fill memory.
    private static func limitedData(_ session: URLSession, _ request: URLRequest, limit: Int64) async throws -> (Data, URLResponse) {
        let (bytes, response) = try await session.bytes(for: request)
        if response.expectedContentLength > limit {
            bytes.task.cancel()
            throw DownloadSizeLimit.tooLarge(limit)
        }
        var data = Data()
        if response.expectedContentLength > 0 { data.reserveCapacity(Int(response.expectedContentLength)) }
        for try await byte in bytes {
            data.append(byte)
            if data.count > limit {
                bytes.task.cancel()
                throw DownloadSizeLimit.tooLarge(limit)
            }
        }
        return (data, response)
    }

    static func mapped(_ error: any Error) -> ZiplineError {
        switch error {
        case let error as ZiplineError: error
        case is CancellationError: .cancelled
        case let error as URLError where error.code == .cancelled: .cancelled
        default: .network(error.localizedDescription)
        }
    }

    /// Method, path (without query), outcome and time; for uploads also the chunk range. Never headers or body.
    private static func log(_ request: HTTPRequest, _ outcome: String, level: OSLogType, since start: ContinuousClock.Instant) {
        let elapsed = (ContinuousClock.now - start).components
        let ms = elapsed.seconds * 1000 + elapsed.attoseconds / 1_000_000_000_000_000
        let method = request.method.rawValue, path = request.path
        if case .file = request.body {
            let part = request.headers["content-range"] ?? "whole"
            Logger.upload.log(level: level, "\(method, privacy: .public) \(path, privacy: .public) [\(part, privacy: .public)] → \(outcome, privacy: .public) (\(ms) ms)")
        } else {
            Logger.network.log(level: level, "\(method, privacy: .public) \(path, privacy: .public) → \(outcome, privacy: .public) (\(ms) ms)")
        }
    }
}

/// Upload progress from `didSendBodyData`.
private final class UploadProgressDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    // @unchecked: only stores an immutable, Sendable closure.
    private let handler: ProgressHandler

    init(_ handler: @escaping ProgressHandler) {
        self.handler = handler
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
                    totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        handler(totalBytesSent, totalBytesExpectedToSend)
    }
}
