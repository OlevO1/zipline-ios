import SwiftUI
import ZiplineKit

/// Horizontally paged pages built from the loaded files. Lazy: only the visible page is built,
/// so it doesn't slow down even with hundreds of files (hence not `TabView(.page)`).
struct FilePager: View {
    let model: FileListModel
    let client: ZiplineClient
    @Binding var currentID: String?
    /// Tokens of the unlocked password-protected files (file ID → token).
    let accessTokens: [String: String]
    /// Files found to be locked based on a 3018 response (for search results without a password flag).
    let lockedIDs: Set<String>
    let markLocked: (String) -> Void
    /// The area under the bars: the pager is full screen, so non-image pages are inset by this much.
    let contentInsets: EdgeInsets
    let downloadingID: String?
    let toggleControls: () -> Void
    let openDocument: (ZiplineFile) -> Void
    /// nil on success, otherwise the error message.
    let unlock: (ZiplineFile, String) async -> String?

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(model.files) { file in
                    page(for: file)
                        .containerRelativeFrame([.horizontal, .vertical])
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $currentID)
        .scrollIndicators(.hidden)
    }

    @ViewBuilder private func page(for file: ZiplineFile) -> some View {
        let accessToken = accessTokens[file.id]
        if (file.password == true || lockedIDs.contains(file.id)) && accessToken == nil {
            PasswordPromptPage(file: file) { password in
                await unlock(file, password)
            }
            .padding(contentInsets)
        } else if file.kind == .image {
            // The image extends under the bars too (the bars are glass above it); they disappear on tap.
            ImageZoomView(file: file, client: client, accessToken: accessToken, onTap: toggleControls,
                          onLocked: { markLocked(file.id) })
        } else {
            content(for: file, accessToken: accessToken)
                .padding(contentInsets)
        }
    }

    @ViewBuilder private func content(for file: ZiplineFile, accessToken: String?) -> some View {
        switch file.kind {
        case .image:
            EmptyView()
        case .video, .audio:
            VideoView(file: file, client: client, accessToken: accessToken, isActive: file.id == currentID,
                      onLocked: { markLocked(file.id) })
        case .text:
            TextFileView(file: file, client: client, accessToken: accessToken, onLocked: { markLocked(file.id) })
        case .pdf, .other:
            DocumentPageView(file: file, isDownloading: downloadingID == file.id) {
                openDocument(file)
            }
        }
    }
}
