import Foundation

/// Result of a successful upload.
public struct UploadedFile: Codable, Sendable, Hashable, Identifiable {
    public let id: String, name: String, mimeType: String, url: URL, deletesAt: Date?, pending: Bool

    public init(id: String, name: String, mimeType: String, url: URL, deletesAt: Date?, pending: Bool) {
        self.id = id
        self.name = name
        self.mimeType = mimeType
        self.url = url
        self.deletesAt = deletesAt
        self.pending = pending
    }
}

/// Uploading one file: in one piece (`/api/upload`) or chunked (`/api/upload/partial`, with a token chain), with retries.
/// The multipart body is written to a temp file per chunk and deleted right after the request.
public actor Uploader {
    private var client: ZiplineClient
    private var chunks: ChunkConfig
    private let retry: RetryPolicy
    private let tempDirectory: URL

    public init(client: ZiplineClient, chunks: ChunkConfig, retry: RetryPolicy = .default, tempDirectory: URL) {
        self.client = client
        self.chunks = chunks
        self.retry = retry
        self.tempDirectory = tempDirectory
    }

    /// After a token swap or a late server config: following requests use it, the queue stays.
    public func configure(client: ZiplineClient, chunks: ChunkConfig) {
        self.client = client
        self.chunks = chunks
    }

    /// `progress` reports in bytes of the source file (without the multipart framing), never decreases, and ends with `(size, size)`.
    public func upload(_ source: UploadSource, options: UploadOptions, progress: @escaping ProgressHandler) async throws(ZiplineError) -> UploadedFile {
        if let limit = chunks.maxFileSize, source.size > limit { throw .fileTooLarge(limit: limit) }
        let reporter = ProgressReporter(total: source.size, handler: progress)

        // only the partial endpoint stores a non-ASCII original name correctly, so we use it even for small files
        let unicodeOriginalName = chunks.enabled && options.keepOriginalName && source.size > 0
            && !source.filename.unicodeScalars.allSatisfy(\.isASCII)
        let file: UploadedFile
        if let ranges = ChunkPlan.ranges(size: source.size, config: chunks) ?? (unicodeOriginalName ? [0...(source.size - 1)] : nil) {
            file = try await uploadChunked(source, ranges: ranges, options: options, reporter: reporter)
        } else {
            let response = try await sendPart(source, range: nil, path: "/api/upload", headers: options.headers(), reporter: reporter)
            file = try uploadedFile(from: response, domain: options.domain)
        }
        reporter.finish()
        return file
    }

    // MARK: - Chunked

    private func uploadChunked(_ source: UploadSource, ranges: [ClosedRange<Int64>], options: UploadOptions,
                               reporter: ProgressReporter) async throws(ZiplineError) -> UploadedFile {
        var restarts = 0
        while true {
            do {
                return try await uploadChain(source, ranges: ranges, options: options, reporter: reporter)
            } catch .api(_, 1003, _) where restarts < retry.maxRetries {
                // expired / already used token (after an interrupted chunk the server drops the parts): start over, after a delay
                do {
                    try await retry.sleep(retry.delay(beforeRetry: restarts))
                } catch {
                    throw .cancelled
                }
                restarts += 1
                reporter.restart()
            }
        }
    }

    private func uploadChain(_ source: UploadSource, ranges: [ClosedRange<Int64>], options: UploadOptions,
                             reporter: ProgressReporter) async throws(ZiplineError) -> UploadedFile {
        var token: String?
        for (index, range) in ranges.enumerated() {
            let isLast = index == ranges.count - 1
            var headers = options.headers()
            headers["content-range"] = "bytes \(range.lowerBound)-\(range.upperBound)/\(source.size)"
            headers["x-zipline-p-filename"] = source.filename.uriComponentEncoded
            headers["x-zipline-p-content-type"] = source.mimeType
            headers["x-zipline-p-content-length"] = String(source.size)
            headers["x-zipline-p-lastchunk"] = isLast ? "true" : "false"
            headers["x-zipline-p-token"] = token

            let response = try await sendPart(source, range: range, path: "/api/upload/partial", headers: headers, reporter: reporter)
            if isLast { return try uploadedFile(from: response, domain: options.domain) }
            // a non-final response may contain "files" too; the token indicates continuation
            guard let next = response.partialToken else { throw .decoding("The server didn't return a continuation token.") }
            token = next
        }
        throw .decoding("Empty chunk plan.")
    }

    // MARK: - A single request

    /// Writes the multipart body of the file (or part), sends it with retries, then deletes the body.
    private func sendPart(_ source: UploadSource, range: ClosedRange<Int64>?, path: String, headers: [String: String],
                          reporter: ProgressReporter) async throws(ZiplineError) -> UploadResponse {
        let boundary = "zipline-" + UUID().uuidString
        let bodyURL = tempDirectory.appendingPathComponent(boundary + ".multipart")
        do {
            try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
        } catch {
            throw .file("Couldn't create the temporary folder.")
        }
        defer { try? FileManager.default.removeItem(at: bodyURL) }

        let bodyLength = try Multipart.writeBody(source: source, range: range, boundary: boundary, to: bodyURL)
        let partLength = range.map { $0.upperBound - $0.lowerBound + 1 } ?? source.size
        let request = HTTPRequest(.post, path, headers: headers,
                                  body: .file(bodyURL, contentType: Multipart.contentType(boundary: boundary)), timeout: 120)
        let response = try await sendWithRetry(request, progress: reporter.part(length: partLength, bodyLength: bodyLength))
        reporter.complete(partLength)
        return response
    }

    private func sendWithRetry(_ request: HTTPRequest, progress: @escaping ProgressHandler) async throws(ZiplineError) -> UploadResponse {
        var attempt = 0
        while true {
            if Task.isCancelled { throw .cancelled }
            do {
                return try await client.send(request, as: UploadResponse.self, progress: progress)
            } catch {
                if Task.isCancelled { throw .cancelled }
                guard attempt < retry.maxRetries, RetryPolicy.isRetryable(error) else { throw error }
                do {
                    try await retry.sleep(retry.delay(beforeRetry: attempt))
                } catch {
                    throw .cancelled
                }
                attempt += 1
            }
        }
    }

    private func uploadedFile(from response: UploadResponse, domain: String?) throws(ZiplineError) -> UploadedFile {
        guard let file = response.files?.first else { throw .decoding("The server didn't return a file.") }
        return UploadedFile(id: file.id, name: file.name, mimeType: file.type, url: client.absoluteURL(file.url, domain: domain),
                            deletesAt: response.deletesAt.flatMap(ZiplineJSON.parseDate), pending: file.pending ?? false)
    }
}

/// `ApiUploadResponse` / `ApiUploadPartialResponse`.
struct UploadResponse: Decodable, Sendable {
    struct File: Decodable, Sendable {
        let id: String, name: String, type: String, url: String
        let pending: Bool?
    }

    let files: [File]?
    let deletesAt: String?
    let partialToken: String?
}

/// Scales the transport's (body byte) progress to source file bytes and keeps it monotonic (no going back on retry).
final class ProgressReporter: @unchecked Sendable {
    private let lock = NSLock()
    private let total: Int64
    private let handler: ProgressHandler
    private var base: Int64 = 0          // sum of the parts already done
    private var reported: Int64 = -1

    init(total: Int64, handler: @escaping ProgressHandler) {
        self.total = total
        self.handler = handler
    }

    /// Progress of sending a part of `length` bytes; the transport reports on the multipart body of `bodyLength` bytes.
    func part(length: Int64, bodyLength: Int64) -> ProgressHandler {
        { [self] sent, _ in
            let fraction = bodyLength > 0 ? min(1, max(0, Double(sent) / Double(bodyLength))) : 1
            report { $0 + Int64(Double(length) * fraction) }
        }
    }

    func complete(_ length: Int64) {
        lock.withLock { base += length }
        report { $0 }
    }

    /// Chain restart: the finished parts are lost, but the displayed value doesn't decrease.
    func restart() {
        lock.withLock { base = 0 }
    }

    func finish() {
        report { _ in total }
    }

    private func report(_ value: (Int64) -> Int64) {
        let next: Int64? = lock.withLock {
            let candidate = min(total, value(base))
            guard candidate > reported else { return nil }
            reported = candidate
            return candidate
        }
        if let next { handler(next, total) }
    }
}
