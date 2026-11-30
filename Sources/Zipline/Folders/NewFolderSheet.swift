import SwiftUI
import ZiplineKit
import ZiplineUI

struct NewFolderSheet: View {
    @Environment(SessionManager.self) private var session
    @Environment(\.dismiss) private var dismiss
    let onCreated: () async -> Void

    @State private var name = ""
    @State private var isPublic = false
    @State private var parentID: String?
    @State private var error: ZiplineError?
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            Form {
                if let error {
                    ErrorBanner(error)
                }
                TextField("Name", text: $name)
                Toggle("Public", isOn: $isPublic)
                if let client = session.client {
                    Section("Parent Folder") {
                        FolderPicker(client: client, selection: $parentID, noneTitle: "Root")
                    }
                }
            }
            .navigationTitle("New Folder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { Task { await create() } }
                        .disabled(trimmedName.isEmpty || isSaving)
                }
            }
        }
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

    private func create() async {
        guard let client = session.client else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            _ = try await client.createFolder(name: trimmedName, isPublic: isPublic, parentID: parentID)
            await onCreated()
            dismiss()
        } catch {
            self.error = error.logged()
        }
    }
}
