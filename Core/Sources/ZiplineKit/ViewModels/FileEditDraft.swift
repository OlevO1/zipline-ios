import Foundation

/// State of the file edit sheet → `FilePatch` (with only the changed fields).
public struct FileEditDraft: Sendable, Equatable {
    public var name: String
    public var originalName: String
    public var tagIDs: Set<String>
    /// Left empty, the password doesn't change.
    public var newPassword = ""
    public var removePassword = false
    /// nil = unlimited.
    public var maxViews: Int?
    public var favorite: Bool

    public init(file: ZiplineFile) {
        name = file.name
        originalName = file.originalName ?? ""
        tagIDs = Self.tagIDs(of: file)
        maxViews = Self.limit(of: file)
        favorite = file.favorite == true
    }

    public func patch(for file: ZiplineFile) -> FilePatch {
        var patch = FilePatch()

        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty, name != file.name { patch.name = name }

        let originalName = originalName.trimmingCharacters(in: .whitespacesAndNewlines)
        // the server rejects empty (zod: min(1)), so clearing sends nothing
        if !originalName.isEmpty, originalName != (file.originalName ?? "") { patch.originalName = originalName }

        if tagIDs != Self.tagIDs(of: file) { patch.tags = tagIDs.sorted() }

        if removePassword {
            patch.password = .clear
        } else if !newPassword.isEmpty {
            patch.password = .set(newPassword)
        }

        // The server doesn't accept null (zod: number().min(0)); 0 means unlimited.
        if maxViews != Self.limit(of: file) { patch.maxViews = maxViews ?? 0 }

        if favorite != (file.favorite == true) { patch.favorite = favorite }
        return patch
    }

    public func hasChanges(for file: ZiplineFile) -> Bool {
        patch(for: file) != FilePatch()
    }

    private static func tagIDs(of file: ZiplineFile) -> Set<String> {
        Set((file.tags ?? []).map(\.id))
    }

    /// The stored limit; both null and 0 mean unlimited.
    private static func limit(of file: ZiplineFile) -> Int? {
        guard let maxViews = file.maxViews, maxViews > 0 else { return nil }
        return maxViews
    }
}
