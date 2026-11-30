import SwiftUI
import ZiplineKit
import ZiplineUI

/// The subfolder section above the folder's file grid (compact card, drill-down).
struct SubfolderList: View {
    let folders: [Folder]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(folders) { folder in
                NavigationLink(value: folder) {
                    HStack {
                        FolderRow(folder: folder)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 10)
                    .contentShape(.rect)
                }
                .buttonStyle(.pressable)
                if folder.id != folders.last?.id {
                    Divider()
                }
            }
        }
        .padding(.horizontal, Theme.spacing)
        .background(Theme.cardBackground, in: .rect(cornerRadius: Theme.cardCornerRadius))
        .padding(.horizontal, Theme.spacing)
        .padding(.bottom, Theme.smallSpacing)
    }
}
