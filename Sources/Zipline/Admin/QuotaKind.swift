/// The server's `quota.filesType` values (`users/[id]/index.ts`).
enum QuotaKind: String, CaseIterable {
    case none = "NONE", bytes = "BY_BYTES", files = "BY_FILES"

    var title: String {
        switch self {
        case .none: "None"
        case .bytes: "By Size"
        case .files: "By File Count"
        }
    }
}
