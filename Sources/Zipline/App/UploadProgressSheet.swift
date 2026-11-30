import SwiftUI
import ZiplineKit
import ZiplineUI

/// The list that opens when tapping the upload status bar.
struct UploadProgressSheet: View {
    let queue: UploadQueue

    @Environment(\.dismiss) private var dismiss
    @State private var toast: String?

    var body: some View {
        NavigationStack {
            UploadProgressList(queue: queue)
                .navigationTitle("Uploads")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close, action: dismiss.callAsFunction)
                    }
                }
        }
        .toast($toast)
    }
}
