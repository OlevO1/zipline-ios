import Foundation
import os
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import ZiplineKit

/// Copies the items to upload into temp files (`tmp/ZiplineUploads/<uuid>/<name>`), so the `Uploader` can stream from there.
/// The content is never held in memory as a whole (because of the share extension's ~120 MB limit).
public enum UploadStaging {
    public static var directory: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("ZiplineUploads", isDirectory: true)
    }

    /// A photo picker item. The HEIC → JPEG conversion is done by `PhotosPicker(preferredItemEncoding: .compatible)`.
    public static func stage(_ item: PhotosPickerItem) async throws(ZiplineError) -> UploadSource {
        let staged: StagedFile?
        do {
            staged = try await item.loadTransferable(type: StagedFile.self)
        } catch {
            throw unreadable("the selected item")
        }
        guard let staged else { throw unreadable("the selected item") }
        return staged.source
    }

    /// A file picked from the Files app (`fileImporter`): security-scoped copy.
    public static func stage(fileAt url: URL) throws(ZiplineError) -> UploadSource {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        return try copy(url, named: url.lastPathComponent)
    }

    /// Text as `.txt`.
    public static func stage(text: String) throws(ZiplineError) -> UploadSource {
        let filename = UploadSource.textFilename(for: text)
        let target = try newSlot(for: filename)
        do {
            try Data(text.utf8).write(to: target)
        } catch {
            throw unreadable(filename)
        }
        return UploadSource(fileURL: target, filename: filename, mimeType: "text/plain; charset=utf-8", size: Int64(text.utf8.count))
    }

    /// An image pasted from the clipboard: PNG if it has an alpha channel, otherwise JPEG.
    public static func stage(image: UIImage) throws(ZiplineError) -> UploadSource {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: Date())
        let alpha: Bool = switch image.cgImage?.alphaInfo {
        case .first, .last, .premultipliedFirst, .premultipliedLast, .alphaOnly: true
        default: false
        }
        let (data, ext, mime) = alpha
            ? (image.pngData(), "png", "image/png")
            : (image.jpegData(compressionQuality: 0.9), "jpg", "image/jpeg")
        let filename = "pasted-\(stamp).\(ext)"
        guard let data else { throw unreadable(filename) }
        let target = try newSlot(for: filename)
        do {
            try data.write(to: target)
        } catch {
            throw unreadable(filename)
        }
        return UploadSource(fileURL: target, filename: filename, mimeType: mime, size: Int64(data.count))
    }

    /// A share extension / drag & drop item. With `compatibleImages` it asks for JPEG, if the provider can supply one.
    public static func stage(provider: NSItemProvider, compatibleImages: Bool) async throws(ZiplineError) -> UploadSource {
        // only types that can be stored as a file (the Live Photo bundle and other directory types are skipped)
        let types = provider.registeredContentTypes.filter { $0.conforms(to: .data) }
        let jpeg = compatibleImages ? types.first { $0.conforms(to: .jpeg) } : nil
        let suggested = provider.suggestedName
        guard let type = jpeg ?? types.first else { throw unreadable(suggested ?? "the shared item") }

        let result: Result<UploadSource, ZiplineError> = await withCheckedContinuation { continuation in
            _ = provider.loadFileRepresentation(for: type, openInPlace: false) { url, _, _ in
                guard let url else {
                    continuation.resume(returning: .failure(unreadable(suggested ?? "the shared item")))
                    return
                }
                // the system deletes the file after the callback, so we copy here, synchronously
                continuation.resume(returning: Result { () throws(ZiplineError) in
                    try copy(url, named: filename(suggested: suggested, type: type, file: url))
                })
            }
        }
        return try result.get()
    }

    /// Deletes one staged file with its own `<uuid>` folder; leaves anything that isn't in here alone.
    public static func remove(_ source: UploadSource) {
        let slot = source.fileURL.deletingLastPathComponent()
        guard slot.deletingLastPathComponent().standardizedFileURL == directory.standardizedFileURL else { return }
        try? FileManager.default.removeItem(at: slot)
    }

    /// Deletes every staged file (on sign-out).
    public static func removeAll() {
        try? FileManager.default.removeItem(at: directory)
    }

    /// Deletes old (abandoned) staging items, each by its modification time.
    public static func removeStale(olderThan age: Duration = .seconds(86_400)) {
        let fm = FileManager.default
        let seconds = Double(age.components.seconds) + Double(age.components.attoseconds) / 1e18
        let cutoff = Date().addingTimeInterval(-seconds)
        let items = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for item in items {
            let modified = (try? item.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            if modified < cutoff { try? fm.removeItem(at: item) }
        }
    }

    // MARK: - Internal

    /// `StagedFile` also calls this from its `FileRepresentation` callback.
    static func copy(_ url: URL, named name: String) throws(ZiplineError) -> UploadSource {
        let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values?.isSymbolicLink != true, values?.isRegularFile != false else { throw unreadable(name) }
        let target = try newSlot(for: name)
        do {
            try FileManager.default.copyItem(at: url, to: target)
            let size = try FileManager.default.attributesOfItem(atPath: target.path)[.size] as? NSNumber
            let source = UploadSource(fileURL: target, filename: target.lastPathComponent, mimeType: mimeType(for: target),
                                      size: size?.int64Value ?? 0)
            Logger.upload.debug("staged: \(source.filename, privacy: .private), \(source.mimeType, privacy: .public), \(source.size) bytes")
            return source
        } catch {
            throw unreadable(name)
        }
    }

    /// `directory/<uuid>/<name>`; the folder is created and the name made filename-safe.
    private static func newSlot(for name: String) throws(ZiplineError) -> URL {
        let folder = directory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw unreadable(name)
        }
        let safe = name.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
        return folder.appendingPathComponent(safe.isEmpty || safe == "." || safe == ".." ? "file" : safe)
    }

    /// `suggestedName` + the loaded type's extension (replaces an old, known extension: "IMG_1.HEIC" + jpeg → "IMG_1.jpeg").
    private static func filename(suggested: String?, type: UTType, file: URL) -> String {
        var base = suggested ?? file.deletingPathExtension().lastPathComponent
        let oldExtension = (base as NSString).pathExtension
        if !oldExtension.isEmpty, UTType(filenameExtension: oldExtension)?.isDynamic == false {
            base = (base as NSString).deletingPathExtension
        }
        let ext = type.preferredFilenameExtension ?? file.pathExtension
        // An unknown (dynamic) extension stayed in the name: avoid "file.xyz.xyz".
        guard !ext.isEmpty, (base as NSString).pathExtension.lowercased() != ext.lowercased() else { return base }
        return "\(base).\(ext)"
    }

    private static func mimeType(for url: URL) -> String {
        UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
    }

    private static func unreadable(_ name: String) -> ZiplineError {
        Logger.upload.error("staging failed: \(name, privacy: .private)")
        return .file("Couldn't read \(name).")
    }
}
