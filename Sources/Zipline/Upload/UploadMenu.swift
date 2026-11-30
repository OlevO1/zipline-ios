import SwiftUI

/// The gallery's "+" button (one of the few glass elements: `.glassProminent`).
/// The pickers and the upload sheet are attached to the screen (`uploadPresentations`).
struct UploadMenu: View {
    let flow: UploadFlowModel

    var body: some View {
        // While preparing (temp copying) a spinner in place of "+" signals that the selection was received.
        if flow.isStaging {
            ProgressView()
                .accessibilityLabel("Preparing")
        } else {
            Menu("Upload", systemImage: "plus") {
                Button("Photos and Videos", systemImage: "photo.on.rectangle", action: flow.pickPhotos)
                Button("Files", systemImage: "folder", action: flow.pickFiles)
                Button("Paste from Clipboard", systemImage: "doc.on.clipboard", action: flow.paste)
            }
            .buttonStyle(.glassProminent)
        }
    }
}
