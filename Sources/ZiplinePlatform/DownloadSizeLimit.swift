import Foundation
import ZiplineKit

/// Size caps for what a server may send, so a malicious or broken server can't fill memory or disk.
public enum DownloadSizeLimit {
    /// API responses (JSON, error bodies, the 1 MB text preview) are read into memory.
    public static let apiResponse: Int64 = 32 << 20
    /// An image downloaded only to be downsampled for display.
    public static let image: Int64 = 200 << 20
    /// Decoding refuses images with more pixels than this (a tiny file can claim enormous dimensions).
    public static let imagePixels = 250_000_000

    /// Not `.network`: the user would read "Can't reach the server".
    static func tooLarge(_ limit: Int64) -> ZiplineError {
        .decoding("The server sent more data than expected (over \(ByteSize.format(limit))).")
    }
}

/// Cancels a download task as soon as it exceeds `limit` bytes (or announces a larger body).
final class SizeLimitDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    // @unchecked: `exceeded` is written once from the session's delegate queue and read after the task ends.
    let limit: Int64
    private(set) var exceeded = false

    init(limit: Int64) {
        self.limit = limit
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        if totalBytesWritten > limit || totalBytesExpectedToWrite > limit {
            exceeded = true
            downloadTask.cancel()
        }
    }

    // Required by the protocol; the async `download(for:delegate:)` hands the file back itself.
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}
}

extension FileHandle {
    /// At most `count` bytes from the start of a file, for reading a (possibly huge) error body.
    public static func prefix(of url: URL, count: Int = 64 << 10) -> Data {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return Data() }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: count)) ?? Data()
    }
}
