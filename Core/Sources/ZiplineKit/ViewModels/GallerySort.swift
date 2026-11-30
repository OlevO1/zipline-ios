import Foundation

/// The gallery sort order.
public enum GallerySort: String, CaseIterable, Sendable, Identifiable {
    case newest, oldest, name, size, views, expiry

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .newest: "Newest"
        case .oldest: "Oldest"
        case .name: "Name"
        case .size: "Size"
        case .views: "Views"
        case .expiry: "Expiration"
        }
    }
}
