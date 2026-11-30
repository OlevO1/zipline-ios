import Foundation
import ZiplineKit
import ZiplinePlatform

/// Authenticated download to a temporary file (QuickLook, "Save to Photos", folder ZIP export, data export).
/// The content streams to disk and is never held in memory as a whole.
enum FileDownloader {
    /// Session without cookies or cache, so it doesn't mix with the app's other requests.
    private static let session = RedirectGuard.makeSession()

    private static var directory: URL {
        FileManager.default.temporaryDirectory.appending(path: "ZiplineDownloads", directoryHint: .isDirectory)
    }

    /// The downloaded file gets its original name (QuickLook and Photos detect the type from the extension).
    static func download(_ file: ZiplineFile, client: ZiplineClient, accessToken: String?) async throws(ZiplineError) -> URL {
        try await download(client.rawRequest(fileID: file.id, download: true, accessToken: accessToken),
                           as: file.name, client: client, timeout: 120)
    }

    /// - Parameter timeout: until the first byte of the response; the server assembles the ZIP before the first byte.
    static func download(_ request: HTTPRequest, as filename: String, client: ZiplineClient,
                         timeout: TimeInterval) async throws(ZiplineError) -> URL {
        var request = client.urlRequest(request)
        request.timeoutInterval = timeout
        let temporary: URL, response: URLResponse
        do {
            (temporary, response) = try await session.download(for: request)
        } catch is CancellationError {
            throw .cancelled
        } catch let error as URLError where error.code == .cancelled {
            throw .cancelled
        } catch {
            throw .network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            defer { try? FileManager.default.removeItem(at: temporary) }
            guard let http = response as? HTTPURLResponse else { throw .network("Not an HTTP response") }
            // The error body is small JSON ({error, code}); the precise message comes from it. Only its beginning is read into memory.
            throw ZiplineClient.apiError(HTTPResponse(status: http.statusCode, body: FileHandle.prefix(of: temporary)))
        }
        do {
            // Own subfolder: downloads with the same name don't overwrite each other.
            let folder = directory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let destination = folder.appending(path: safeName(filename))
            try FileManager.default.moveItem(at: temporary, to: destination)
            return destination
        } catch {
            throw .file("Couldn't save the downloaded file.")
        }
    }

    static func removeAll() {
        try? FileManager.default.removeItem(at: directory)
    }

    private static func safeName(_ name: String) -> String {
        let cleaned = name.replacing("/", with: "_")
        return cleaned.isEmpty ? "file" : cleaned
    }
}
