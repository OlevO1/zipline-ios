import SwiftUI
import ZiplineKit

/// The context menu of a grid item.
struct FileContextMenu: View {
    let file: ZiplineFile
    let actions: FileActions
    let move: () -> Void
    let delete: () -> Void

    var body: some View {
        Button("Copy Link", systemImage: "link") {
            actions.copyLinks([file])
        }
        if let url = actions.publicURL(for: file) {
            ShareLink("Share", item: url)
        }
        Button(isFavorite ? "Unfavorite" : "Favorite", systemImage: isFavorite ? "heart.slash" : "heart") {
            Task { await actions.setFavorite([file], !isFavorite) }
        }
        Button("Move to Folder…", systemImage: "folder", action: move)
        Button("Delete", systemImage: "trash", role: .destructive, action: delete)
    }

    private var isFavorite: Bool { file.favorite == true }
}
