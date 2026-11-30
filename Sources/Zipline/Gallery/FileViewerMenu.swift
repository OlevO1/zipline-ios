import SwiftUI
import ZiplineKit

/// The viewer's top menu.
struct FileViewerMenu: View {
    let file: ZiplineFile
    let isBusy: Bool
    let saveToPhotos: () -> Void
    let openElsewhere: () -> Void
    let edit: () -> Void
    let move: () -> Void

    var body: some View {
        Menu("More", systemImage: "ellipsis") {
            if file.kind == .image || file.kind == .video {
                Button("Save to Photos", systemImage: "square.and.arrow.down", action: saveToPhotos)
                    .disabled(isBusy)
            }
            Button("Open in Another App", systemImage: "arrow.up.forward.app", action: openElsewhere)
                .disabled(isBusy)
            Button("Edit", systemImage: "pencil", action: edit)
            Button("Move to Folder…", systemImage: "folder", action: move)
        }
    }
}
