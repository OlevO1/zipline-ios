import Foundation
import os
import UniformTypeIdentifiers
import ZiplineKit

/// What we received from the share sheet, prepared for upload. Files are already in temp files.
public struct SharedPayload: Sendable {
    public var files: [UploadSource]
    public var webURLs: [URL]
    public var texts: [String]
    /// This many items couldn't be read.
    public var failedCount: Int

    public init(files: [UploadSource] = [], webURLs: [URL] = [], texts: [String] = [], failedCount: Int = 0) {
        self.files = files
        self.webURLs = webURLs
        self.texts = texts
        self.failedCount = failedCount
    }

    public var isEmpty: Bool { files.isEmpty && webURLs.isEmpty && texts.isEmpty }
}

/// Sorts the share extension's input (`NSExtensionItem.attachments`) into web link, file or text.
public enum SharedItemLoader {
    /// At most this many items load at once, because of memory (the extension's limit is ~120 MB).
    private static let maxConcurrent = 4

    @MainActor public static func load(_ items: [NSExtensionItem], compatibleImages: Bool) async -> SharedPayload {
        let providers = items.flatMap { $0.attachments ?? [] }.map(Provider.init)
        var loaded = [Loaded?](repeating: nil, count: providers.count)

        await withTaskGroup(of: (Int, Loaded).self) { group in
            var next = 0
            func addNext() {
                guard next < providers.count else { return }
                let index = next, provider = providers[next]
                next += 1
                group.addTask { (index, await load(provider.value, compatibleImages: compatibleImages)) }
            }
            for _ in 0..<maxConcurrent { addNext() }
            for await (index, result) in group {
                loaded[index] = result
                if case .failed = result {
                    let types = providers[index].value.registeredTypeIdentifiers.joined(separator: ", ")
                    Logger.share.error("unreadable item (\(types, privacy: .public))")
                }
                addNext()
            }
        }

        // In share order, so the confirmation window shows what the user selected.
        var payload = SharedPayload()
        for result in loaded {
            switch result {
            case .file(let source): payload.files.append(source)
            case .webURL(let url): payload.webURLs.append(url)
            case .text(let text): payload.texts.append(text)
            case .failed, nil: payload.failedCount += 1
            }
        }
        return payload
    }

    /// NSItemProvider's loading calls are thread-safe (the callback arrives on an arbitrary queue), the type just isn't marked so.
    private struct Provider: @unchecked Sendable {
        let value: NSItemProvider
    }

    private enum Loaded: Sendable {
        case file(UploadSource), webURL(URL), text(String), failed
    }

    /// Content types always uploaded as files, even if the provider also offers a URL for them.
    private static let fileTypes: [UTType] = [.image, .movie, .audio, .pdf, .fileURL]

    private static func load(_ provider: NSItemProvider, compatibleImages: Bool) async -> Loaded {
        let types = provider.registeredContentTypes
        func has(_ type: UTType) -> Bool { types.contains { $0.conforms(to: type) } }

        // What arrives as a file (e.g. a large .txt or .log from the Files app) isn't read into memory as text.
        let isFileBacked = !provider.registeredTypeIdentifiers(fileOptions: .openInPlace).isEmpty
        if isFileBacked || fileTypes.contains(where: has) {
            return await file(provider, compatibleImages)
        }
        if has(.url) {
            guard let url = await object(URL.self, from: provider) else { return .failed }
            if url.isFileURL { return await file(provider, compatibleImages) }
            return isWebURL(url) ? .webURL(url) : .text(url.absoluteString)
        }
        if has(.plainText) {
            guard let text = await object(String.self, from: provider), !text.isEmpty else { return .failed }
            // Safari sometimes hands over the link as text: that should be shortenable too.
            // Only if the whole text is one link: iOS 17+ URL(string:) also accepts text with spaces.
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.contains(where: \.isWhitespace), let url = URL(string: trimmed), isWebURL(url) { return .webURL(url) }
            return .text(text)
        }
        return await file(provider, compatibleImages)
    }

    private static func file(_ provider: NSItemProvider, _ compatibleImages: Bool) async -> Loaded {
        guard let source = try? await UploadStaging.stage(provider: provider, compatibleImages: compatibleImages) else { return .failed }
        return .file(source)
    }

    private static func isWebURL(_ url: URL) -> Bool {
        (url.scheme?.lowercased() == "http" || url.scheme?.lowercased() == "https") && url.host != nil
    }

    private static func object<T: _ObjectiveCBridgeable & Sendable>(_ type: T.Type, from provider: NSItemProvider) async -> T?
    where T._ObjectiveCType: NSItemProviderReading {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: type) { value, _ in continuation.resume(returning: value) }
        }
    }
}
