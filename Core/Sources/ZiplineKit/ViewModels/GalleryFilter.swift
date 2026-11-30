import Foundation

/// The gallery filter.
public enum GalleryFilter: String, CaseIterable, Sendable, Identifiable {
    case all, media, favorites

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .all: "All Files"
        case .media: "Media Only"
        case .favorites: "Favorites"
        }
    }
}
