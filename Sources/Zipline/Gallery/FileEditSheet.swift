import SwiftUI
import ZiplineKit
import ZiplineUI

/// Editing a file. Only the changed fields are sent to the server (`FileEditDraft`).
struct FileEditSheet: View {
    let file: ZiplineFile
    let client: ZiplineClient
    @Bindable var actions: FileActions

    @Environment(\.dismiss) private var dismiss
    @State private var draft: FileEditDraft
    @State private var tags: [Tag]
    @State private var isSaving = false

    init(file: ZiplineFile, client: ZiplineClient, actions: FileActions) {
        self.file = file
        self.client = client
        self.actions = actions
        _draft = State(initialValue: FileEditDraft(file: file))
        // Until loaded, the file's own tags are shown.
        _tags = State(initialValue: file.tags ?? [])
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $draft.name)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Original Name", text: $draft.originalName)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                if !tags.isEmpty {
                    Section("Tags") {
                        TagChips(tags: tags, selection: $draft.tagIDs)
                    }
                }
                Section("Password") {
                    // Search results carry no password flag (nil): removing it must be possible there too.
                    SecureField(file.password != false ? "New Password" : "Password", text: $draft.newPassword)
                        .textContentType(.newPassword)
                        .disabled(draft.removePassword)
                    if file.password != false {
                        Toggle("Remove Password", isOn: $draft.removePassword)
                    }
                }
                Section {
                    LabeledContent("Max Views") {
                        TextField("Unlimited", value: $draft.maxViews, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                    Toggle("Favorite", isOn: $draft.favorite)
                }
            }
            .navigationTitle("Edit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: dismiss.callAsFunction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Save", action: save)
                            .disabled(!draft.hasChanges(for: file))
                    }
                }
            }
            .interactiveDismissDisabled(isSaving)
        }
        .errorAlert($actions.errorMessage)
        .task { await loadTags() }
    }

    private func save() {
        isSaving = true
        Task {
            let saved = await actions.update(file, draft.patch(for: file))
            isSaving = false
            if saved { dismiss() }
        }
    }

    private func loadTags() async {
        if let all = try? await client.tags(), !all.isEmpty { tags = all }
    }
}
