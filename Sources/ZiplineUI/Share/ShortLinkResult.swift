import Foundation

/// Result of shortening one shared web link.
struct ShortLinkResult: Identifiable {
    let id = UUID()
    let destination: URL
    var link: URL?
    var errorMessage: String?
}
