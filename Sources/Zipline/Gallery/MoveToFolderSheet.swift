import SwiftUI
import ZiplineKit
import ZiplineUI

/// Folder picker for moving.
struct MoveToFolderSheet: View {
    let client: ZiplineClient
    let move: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var folderID: String?

    var body: some View {
        NavigationStack {
            Form {
                FolderPicker(client: client, selection: $folderID)
                    .pickerStyle(.inline)
            }
            .navigationTitle("Move to Folder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: dismiss.callAsFunction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Move", action: confirm)
                        .disabled(folderID == nil)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func confirm() {
        guard let folderID else { return }
        move(folderID)
        dismiss()
    }
}
