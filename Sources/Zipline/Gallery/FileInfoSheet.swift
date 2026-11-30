import SwiftUI
import UIKit
import ZiplineKit
import ZiplineUI

/// The file's details.
struct FileInfoSheet: View {
    let file: ZiplineFile
    let client: ZiplineClient
    let edit: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var folderName: String?
    @State private var toast: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Name", value: file.name)
                    if let originalName = file.originalName, !originalName.isEmpty {
                        LabeledContent("Original Name", value: originalName)
                    }
                    LabeledContent("Type", value: file.type)
                    LabeledContent("Size", value: Formatters.size(file.size))
                        .numericStyle()
                    LabeledContent("Uploaded", value: Formatters.date(file.createdAt))
                    LabeledContent("Expires", value: file.deletesAt.map(Formatters.date) ?? "Never")
                    LabeledContent("Views", value: views)
                        .numericStyle()
                    if file.folderId != nil {
                        LabeledContent("Folder", value: folderName ?? "…")
                    }
                    if file.password == true {
                        Label("Password Protected", systemImage: "lock.fill")
                    }
                }
                if let tags = file.tags, !tags.isEmpty {
                    Section("Tags") {
                        TagChips(tags: tags)
                    }
                }
                Section("ID") {
                    HStack {
                        Text(file.id)
                            .codeStyle()
                            .textSelection(.enabled)
                        Spacer()
                        Button("Copy", systemImage: "doc.on.doc", action: copyID)
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                    }
                }
                Section {
                    Button("Edit", action: startEditing)
                }
            }
            .navigationTitle("Info")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close, action: dismiss.callAsFunction)
                }
            }
        }
        .toast($toast)
        .presentationDetents([.medium, .large])
        .task { await loadFolderName() }
    }

    private var views: String {
        let views = file.views ?? 0
        if let maxViews = file.maxViews, maxViews > 0 { return "\(views) / \(maxViews)" }
        return "\(views)"
    }

    private func copyID() {
        UIPasteboard.general.string = file.id
        toast = "ID copied"
    }

    private func startEditing() {
        dismiss()
        edit()
    }

    private func loadFolderName() async {
        guard let folderID = file.folderId else { return }
        let folders = (try? await client.folders(includeFiles: false)) ?? []
        folderName = folders.first { $0.id == folderID }?.name ?? folderID
    }
}
