import SwiftUI
import ZiplineKit

/// The viewer's bottom bar (the system `.bottomBar` toolbar, glass by itself).
struct FileViewerBottomBar: ToolbarContent {
    let file: ZiplineFile
    let publicURL: URL?
    let copyLink: () -> Void
    let toggleFavorite: () -> Void
    let showInfo: () -> Void
    let delete: () -> Void

    private var isFavorite: Bool { file.favorite == true }

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .bottomBar) {
            if let publicURL {
                ShareLink("Share", item: publicURL)
                Spacer()
            }
            Button("Copy Link", systemImage: "link", action: copyLink)
            Spacer()
            Button(isFavorite ? "Unfavorite" : "Favorite", systemImage: isFavorite ? "heart.fill" : "heart", action: toggleFavorite)
                .contentTransition(.symbolEffect(.replace))
            Spacer()
            Button("Info", systemImage: "info.circle", action: showInfo)
            Spacer()
            Button("Delete", systemImage: "trash", role: .destructive, action: delete)
        }
    }
}
