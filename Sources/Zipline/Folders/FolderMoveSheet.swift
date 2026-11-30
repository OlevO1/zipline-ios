import SwiftUI
import ZiplineKit
import ZiplineUI

/// Choosing the folder's new parent; no selection means the root.
struct FolderMoveSheet: View {
    @Environment(SessionManager.self) private var session
    @Environment(\.dismiss) private var dismiss
    private let folder: Folder
    private let onMoved: (Folder) -> Void

    @State private var parentID: String?
    @State private var error: ZiplineError?
    @State private var isSaving = false

    init(folder: Folder, onMoved: @escaping (Folder) -> Void) {
        self.folder = folder
        self.onMoved = onMoved
        _parentID = State(initialValue: folder.parentId)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let error {
                    ErrorBanner(error)
                }
                if let client = session.client {
                    FolderPicker(client: client, selection: $parentID, noneTitle: "Root")
                }
            }
            .navigationTitle("Move")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Move") { Task { await move() } }
                        .disabled(parentID == folder.parentId || parentID == folder.id || isSaving)
                }
            }
        }
    }

    private func move() async {
        guard let client = session.client else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let patch = FolderPatch(parentId: parentID.map { .set($0) } ?? .clear)
            onMoved(try await client.updateFolder(id: folder.id, patch))
            dismiss()
        } catch {
            self.error = error.logged()
        }
    }
}
