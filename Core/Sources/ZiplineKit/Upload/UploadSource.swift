import Foundation

/// A (temp) file prepared for upload. The content never goes into memory, only the path.
public struct UploadSource: Codable, Sendable, Hashable {
    public let fileURL: URL, filename: String, mimeType: String, size: Int64

    public init(fileURL: URL, filename: String, mimeType: String, size: Int64) {
        self.fileURL = fileURL
        self.filename = filename
        self.mimeType = mimeType
        self.size = size
    }

    /// File name for shared text: forbidden characters removed, first 30 characters + `.txt`.
    public static func textFilename(for text: String) -> String {
        let forbidden: Set<Character> = ["/", ":", "\\", "*", "?", "\"", "<", ">", "|"]
        let isSpaceLike: (Character) -> Bool = { c in
            c.isWhitespace || c.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
        }
        let cleaned = String(text.filter { !forbidden.contains($0) }.map { isSpaceLike($0) ? " " : $0 })
            .split(separator: " ")
            .joined(separator: " ")
        let name = String(cleaned.prefix(30)).trimmingCharacters(in: .whitespaces)
        return (name.isEmpty ? "text" : name) + ".txt"
    }
}
