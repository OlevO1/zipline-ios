import Foundation

/// What gets uploaded from the items received from the share sheet, and the confirmation dialog texts.
public struct SharePlan: Sendable, Equatable {
    /// What to do with a shared web link.
    public enum LinkMode: String, Sendable, CaseIterable, Identifiable {
        case shorten, uploadAsText

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .shorten: "Shorten"
            case .uploadAsText: "Upload as Text"
            }
        }
    }

    /// Files within the server's `files.maxFileSize` limit.
    public let uploadable: [UploadSource]
    /// Files over the limit: shown marked, but not uploaded.
    public let oversized: [UploadSource]
    public let linkCount: Int
    public let textCount: Int
    public var linkMode: LinkMode = .shorten

    /// - Parameter maxFileSize: in bytes; nil if the server setting is unknown (then everything fits).
    public init(files: [UploadSource], linkCount: Int, textCount: Int, maxFileSize: Int64?) {
        if let maxFileSize {
            uploadable = files.filter { $0.size <= maxFileSize }
            oversized = files.filter { $0.size > maxFileSize }
        } else {
            uploadable = files
            oversized = []
        }
        self.linkCount = linkCount
        self.textCount = textCount
    }

    public var uploadableBytes: Int64 {
        uploadable.reduce(0) { $0 + $1.size }
    }

    /// Shared links become short links (not a text file).
    public var shortensLinks: Bool {
        linkCount > 0 && linkMode == .shorten
    }

    public var canProceed: Bool {
        !uploadable.isEmpty || textCount > 0 || linkCount > 0
    }

    public var title: String {
        isShortenOnly ? "Shorten the link with Zipline?" : "Upload to Zipline?"
    }

    public var actionTitle: String {
        isShortenOnly ? "Shorten" : "Upload"
    }

    /// We shorten a link only when there is no file or text to upload alongside it.
    private var isShortenOnly: Bool {
        shortensLinks && uploadable.isEmpty && textCount == 0
    }
}
