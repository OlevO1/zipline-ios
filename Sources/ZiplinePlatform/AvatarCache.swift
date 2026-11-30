import Foundation

/// The signed-in user's avatar (a data URL) in Caches, shown before the network answers. Deleted on sign-out.
public enum AvatarCache {
    private static let url = URL.cachesDirectory.appending(path: "avatar.txt")

    public static func load() -> String? {
        try? String(contentsOf: url, encoding: .utf8)
    }

    /// nil deletes it (no avatar, or signed out).
    public static func save(_ dataURL: String?) {
        if let dataURL {
            try? dataURL.write(to: url, atomically: true, encoding: .utf8)
        } else {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
