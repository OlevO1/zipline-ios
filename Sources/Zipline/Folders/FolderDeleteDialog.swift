import SwiftUI
import ZiplineKit

/// Folder deletion confirmation with the four `FolderChildrenAction` options.
struct FolderDeleteDialog: ViewModifier {
    let folder: Folder
    @Binding var isPresented: Bool
    let onPick: (FolderChildrenAction) -> Void

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Delete “\(folder.name)”", isPresented: $isPresented, titleVisibility: .visible) {
                Button("Move Subfolders to Root") { onPick(.root) }
                // The server requires a target folder for this; for a root folder it would be the same as the previous one.
                if folder.parentId != nil {
                    Button("Move Subfolders to Parent Folder") { onPick(.folder) }
                }
                Button("Delete Folder and Subfolders") { onPick(.cascade) }
                Button("Delete Everything Including Files", role: .destructive) { onPick(.cascadeFiles) }
            }
            .sensoryFeedback(.warning, trigger: isPresented) { _, new in new }
    }
}
