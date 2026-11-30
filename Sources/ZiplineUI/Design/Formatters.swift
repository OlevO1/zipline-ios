import Foundation
import ZiplineKit

/// Display strings built from the models.
// shortcut: English only; for other languages: String Catalog on a Mac
public enum Formatters {
    /// "12.3 MB"
    public static func size(_ bytes: Int64) -> String {
        ByteSize.format(bytes)
    }

    /// "Today 14:20", "Yesterday 09:05", "3 days ago", "Nov 20, 2026"
    public static func date(_ date: Date) -> String {
        DateText.relative(date, now: .now, calendar: .current)
    }

    /// The file's kind, for the VoiceOver label and the info sheet.
    public static func kindTitle(_ kind: FileKind) -> String {
        switch kind {
        case .image: "image"
        case .video: "video"
        case .audio: "audio"
        case .text: "text"
        case .pdf: "PDF"
        case .other: "file"
        }
    }

    /// The extension in capitals ("PDF"), or nil if there is none.
    public static func fileExtension(_ name: String) -> String? {
        let ext = (name as NSString).pathExtension
        return ext.isEmpty ? nil : ext.uppercased()
    }

    /// "<n> items · <size>"
    public static func itemSummary(count: Int, bytes: Int64) -> String {
        "\(count.counted("item")) · \(size(bytes))"
    }

    /// The toast for links put on the clipboard: "Link copied" / "<n> links copied".
    public static func copiedLinks(_ count: Int) -> String {
        count == 1 ? "Link copied" : "\(count) links copied"
    }

    /// A grid item's VoiceOver label: "<name>, <kind>, <size>[, favorite][, password protected]".
    public static func accessibilityLabel(for file: ZiplineFile) -> String {
        var parts = [file.name, kindTitle(file.kind), size(file.size)]
        if file.favorite == true { parts.append("favorite") }
        if file.password == true { parts.append("password protected") }
        return parts.joined(separator: ", ")
    }
}
