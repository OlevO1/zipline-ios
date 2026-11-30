import SwiftUI
import ZiplineKit
import ZiplineUI

struct FolderRow: View {
    let folder: Folder

    var body: some View {
        HStack {
            Image(systemName: "folder")
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(folder.name)
                if let count = folder.fileCount ?? folder.files?.count {
                    Text(count.counted("file"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .numericStyle()
                }
            }
            Spacer()
            if folder.isPublic == true {
                Image(systemName: "globe")
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Public")
            }
            if folder.allowUploads == true {
                Image(systemName: "tray.and.arrow.down")
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Uploads allowed")
            }
        }
        .accessibilityElement(children: .combine)
    }
}
