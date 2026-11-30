import Foundation

/// `x-zipline-format`
public enum FileNameFormat: String, CaseIterable, Codable, Sendable {
    case random, uuid, date, name, gfycat, randomWords = "random-words"

    public var title: String {
        switch self {
        case .random: "Random"
        case .uuid: "UUID"
        case .date: "Date"
        case .name: "Original Name"
        case .gfycat: "Gfycat"
        case .randomWords: "Random Words"
        }
    }
}

/// `x-zipline-image-compression-type` / `-percent`
public struct ImageCompression: Codable, Sendable, Hashable {
    public var type: String          // jpg, jpeg, png, webp, jxl
    public var percent: Int          // 0–100

    public init(type: String, percent: Int) {
        self.type = type
        self.percent = percent
    }
}

/// Settings of one upload; `headers()` turns them into the server's option headers.
public struct UploadOptions: Codable, Sendable, Hashable {
    public var format: FileNameFormat? = nil
    public var expiry: Expiry = .serverDefault
    public var password: String? = nil
    public var maxViews: Int? = nil
    public var folderID: String? = nil
    public var keepOriginalName = false
    public var compression: ImageCompression? = nil
    public var domain: String? = nil
    public var filename: String? = nil                       // single-file uploads only
    public var extensionless = false
    public var compatibleImages = true                       // client-side: HEIC → JPEG
    public var copyLinkWhenDone = true                       // client-side

    public init() {}

    /// The password is sent in a header that the server reads as latin1: a non-ASCII password would never match later.
    public static func isValidPassword(_ password: String?) -> Bool {
        password?.unicodeScalars.allSatisfy { $0.isASCII && $0.value >= 0x20 && $0.value != 0x7F } ?? true
    }

    public func headers() -> [String: String] {
        var headers: [String: String] = [:]
        headers["x-zipline-format"] = format?.rawValue
        headers["x-zipline-deletes-at"] = expiry.headerValue
        headers["x-zipline-password"] = password.nonEmpty
        headers["x-zipline-max-views"] = maxViews.map(String.init)
        headers["x-zipline-folder"] = folderID.nonEmpty
        if keepOriginalName { headers["x-zipline-original-name"] = "true" }
        if let compression {
            headers["x-zipline-image-compression-type"] = compression.type
            headers["x-zipline-image-compression-percent"] = String(compression.percent)
        }
        headers["x-zipline-domain"] = domain.nonEmpty
        headers["x-zipline-filename"] = filename.nonEmpty?.uriComponentEncoded
        if extensionless { headers["x-zipline-extensionless"] = "true" }
        return headers
    }
}

private extension Optional<String> {
    var nonEmpty: String? { self?.isEmpty == false ? self : nil }
}

extension String {
    private static let uriComponentAllowed = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()")

    /// JavaScript's `encodeURIComponent` (the server reads it with `decodeURIComponent`).
    var uriComponentEncoded: String {
        addingPercentEncoding(withAllowedCharacters: Self.uriComponentAllowed) ?? self
    }
}
