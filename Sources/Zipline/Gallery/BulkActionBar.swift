import SwiftUI

/// The bottom bar in selection mode (the system `.bottomBar` toolbar): bulk actions.
struct BulkActionBar: ToolbarContent {
    let isEnabled: Bool
    let favorite: () -> Void
    let move: () -> Void
    let copyLinks: () -> Void
    let delete: () -> Void

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .bottomBar) {
            Group {
                Button("Favorite", systemImage: "heart", action: favorite)
                Spacer()
                Button("Move", systemImage: "folder", action: move)
                Spacer()
                Button("Copy Links", systemImage: "link", action: copyLinks)
                Spacer()
                Button("Delete", systemImage: "trash", role: .destructive, action: delete)
            }
            .disabled(!isEnabled)
        }
    }
}
