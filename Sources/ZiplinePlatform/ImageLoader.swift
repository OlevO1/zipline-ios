import CryptoKit
import Foundation
import ImageIO
import os
import UIKit
import UniformTypeIdentifiers
import ZiplineKit

/// Authenticated image download + ImageIO downsampling, with a memory and a disk cache of the downsampled images.
///
/// The server sends every file with `Cache-Control: no-store`, so `URLCache` never keeps them. A file's content never
/// changes for its ID, so the downsampled result is cached on disk (Library/Caches) without expiry and survives app
/// restarts; only the size cap evicts it. The download goes to a file and only the downsampled image is decoded, so a
/// large photo never fills memory.
public actor ImageLoader {
    public static let shared = ImageLoader()

    // NSCache is thread-safe: the synchronous lookups below read it without the actor hop.
    private nonisolated(unsafe) let memory: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 96 << 20
        return cache
    }()

    /// Cookie- and cache-free, no redirect to another origin (the token would follow it).
    private static let session = RedirectGuard.makeSession()

    /// Requests in progress by cache key: a cell scrolled out and back in, or two cells of the same file, share one download.
    /// When every waiter is cancelled (the cells scrolled away), the download is cancelled too.
    private var inFlight: [String: Load] = [:]
    /// Images that downloaded but couldn't be decoded (e.g. SVG): not downloaded again in this session.
    private var undecodable: Set<String> = []

    private struct Load {
        let id = UUID()
        let task: Task<Result<UIImage, ZiplineError>, Never>
        var waiters = 1
    }

    /// Disk cache cap; the least recently used images go first.
    private static let diskLimit: Int64 = 400 << 20

    private static var directory: URL {
        URL.cachesDirectory.appending(path: "ZiplineImages", directoryHint: .isDirectory)
    }

    /// Once at launch (app only): the shared URLCache for other requests, and trimming the image cache in the background.
    public static func configureCache() {
        URLCache.shared = URLCache(memoryCapacity: 32 << 20, diskCapacity: 128 << 20)
        Task.detached(priority: .background) { trimDiskCache() }
    }

    /// On sign-out: the cached images belong to the account. Running downloads are cancelled, so they don't
    /// write the disk cache again after the purge.
    public static func removeAll() {
        shared.memory.removeAllObjects()
        try? FileManager.default.removeItem(at: directory)
        Task { await shared.cancelAll() }
    }

    /// Memory-cache hit without waiting (the grid shows it on the first frame, without a spinner or a fade).
    public nonisolated func cachedImage(for request: URLRequest, maxPixelSize: CGFloat) -> UIImage? {
        memory.object(forKey: Self.cacheKey(request, size: Self.bucket(maxPixelSize)) as NSString)
    }

    /// The largest size of this file already in memory (the grid's cell image), as the viewer's placeholder.
    public nonisolated func cachedPreview(for request: URLRequest) -> UIImage? {
        Self.buckets.reversed().lazy.compactMap { self.memory.object(forKey: Self.cacheKey(request, size: $0) as NSString) }.first
    }

    /// The `request` is the result of `ZiplineClient.urlRequest(rawRequest(…))` / `thumbnailRequest(for:)`.
    public func image(for request: URLRequest, maxPixelSize: CGFloat) async throws(ZiplineError) -> UIImage {
        let size = Self.bucket(maxPixelSize)
        let key = Self.cacheKey(request, size: size)
        if let cached = memory.object(forKey: key as NSString) { return cached }
        if undecodable.contains(key) { throw .decoding("Couldn't read the image") }

        let load: Load
        if var running = inFlight[key] {
            running.waiters += 1
            inFlight[key] = running
            load = running
        } else {
            load = Load(task: Task { await Self.load(request, size: size, key: key) })
            inFlight[key] = load
        }
        let result = await withTaskCancellationHandler {
            await load.task.value
        } onCancel: {
            Task { await self.leave(key, load.id) }
        }
        if inFlight[key]?.id == load.id { inFlight[key] = nil }

        switch result {
        case .success(let image):
            memory.setObject(image, forKey: key as NSString, cost: Self.cost(of: image))
            return image
        case .failure(let error):
            if case .decoding = error { undecodable.insert(key) }
            throw error
        }
    }

    /// A cancelled waiter leaves; the last one cancels the download.
    private func leave(_ key: String, _ id: UUID) {
        guard var load = inFlight[key], load.id == id else { return }
        load.waiters -= 1
        if load.waiters > 0 {
            inFlight[key] = load
        } else {
            load.task.cancel()
            inFlight[key] = nil
        }
    }

    private func cancelAll() {
        inFlight.values.forEach { $0.task.cancel() }
        inFlight = [:]
        undecodable = []
    }

    // MARK: - Loading

    private static func load(_ request: URLRequest, size: Int, key: String) async -> Result<UIImage, ZiplineError> {
        let cached = directory.appending(path: key)
        if let image = readDisk(cached) { return .success(image) }

        let path = request.url?.path ?? ""
        let file: URL, response: URLResponse
        let limit = SizeLimitDelegate(limit: DownloadSizeLimit.image)
        do {
            (file, response) = try await session.download(for: request, delegate: limit)
        } catch {
            if limit.exceeded {
                Logger.network.error("image: GET \(path, privacy: .public) → over the size limit, cancelled")
                return .failure(DownloadSizeLimit.tooLarge(limit.limit))
            }
            let mapped = URLSessionTransport.mapped(error)
            if mapped != .cancelled { Logger.network.error("image: GET \(path, privacy: .public) → \(String(describing: mapped), privacy: .public)") }
            return .failure(mapped)
        }
        defer { try? FileManager.default.removeItem(at: file) }

        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            Logger.network.notice("image: GET \(path, privacy: .public) → \(http.statusCode)")
            return .failure(ZiplineClient.apiError(HTTPResponse(status: http.statusCode, body: FileHandle.prefix(of: file))))
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: size,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let source = CGImageSourceCreateWithURL(file as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return .failure(.decoding("Couldn't read the image")) }
        // A small file can claim enormous dimensions; refuse before decoding.
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let width = properties?[kCGImagePropertyPixelWidth] as? Int ?? 0
        let height = properties?[kCGImagePropertyPixelHeight] as? Int ?? 0
        guard width.multipliedReportingOverflow(by: height).partialValue <= DownloadSizeLimit.imagePixels,
              width < 1_000_000, height < 1_000_000
        else { return .failure(.decoding("The image is too large to display")) }
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return .failure(.decoding("Couldn't read the image")) }

        // Cancelled (scrolled away, or signed out meanwhile): nothing goes to the disk cache.
        if Task.isCancelled { return .failure(.cancelled) }
        writeDisk(thumbnail, to: cached)
        return .success(UIImage(cgImage: thumbnail))
    }

    // MARK: - Disk cache

    /// Rounds the requested size up to a few fixed steps, so the grid and the viewer reuse the same cached images.
    static func bucket(_ maxPixelSize: CGFloat) -> Int {
        let wanted = Int(max(maxPixelSize, 1).rounded(.up))
        return buckets.first { $0 >= wanted } ?? 4096
    }

    private static let buckets = [256, 512, 1024, 2048, 4096]

    /// Server, path and size. The query (the access token of a password-protected file) is left out: it changes,
    /// the content does not. The key is a hash, so no file ID or host appears in the cache directory.
    static func cacheKey(_ request: URLRequest, size: Int) -> String {
        let url = request.url
        let identity = "\(url?.scheme ?? "")://\(url?.host() ?? ""):\(url?.port ?? 0)\(url?.path ?? "")#\(size)"
        return SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func readDisk(_ url: URL) -> UIImage? {
        guard let data = try? Data(contentsOf: url), let image = UIImage(data: data) else { return nil }
        // Last use, for the LRU trim.
        try? FileManager.default.setAttributes([.modificationDate: Date.now], ofItemAtPath: url.path)
        // Decoded here, off the main thread; UIImage(data:) would decode lazily at first draw.
        return image.preparingForDisplay() ?? image
    }

    private static func writeDisk(_ image: CGImage, to url: URL) {
        let hasAlpha = ![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo)
        let type = (hasAlpha ? UTType.png : UTType.jpeg).identifier as CFString
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            // Readable after the first unlock: background work needs it while the phone is locked.
            try (data as Data).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            Logger.network.notice("image cache write failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func trimDiskCache() {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .totalFileAllocatedSizeKey]
        guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys)
        else { return }
        var entries = files.compactMap { url -> (url: URL, date: Date, size: Int64)? in
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { return nil }
            return (url, values.contentModificationDate ?? .distantPast, Int64(values.totalFileAllocatedSize ?? 0))
        }
        var total = entries.reduce(0) { $0 + $1.size }
        guard total > diskLimit else { return }
        entries.sort { $0.date < $1.date }
        for entry in entries where total > diskLimit * 3 / 4 {
            try? FileManager.default.removeItem(at: entry.url)
            total -= entry.size
        }
    }

    private static func cost(of image: UIImage) -> Int {
        guard let cgImage = image.cgImage else { return 1 }
        return cgImage.bytesPerRow * cgImage.height
    }
}
