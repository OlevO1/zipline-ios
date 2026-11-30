import SwiftUI
import ZiplineKit
import ZiplineUI

/// "Add Files…": a selection-mode grid of the files outside the folder; the selected ones are added to the folder.
struct AddFilesSheet: View {
    @Environment(\.dismiss) private var dismiss
    private let folderID: String
    private let session: SessionManager
    private let onAdded: (Int) async -> Void

    @State private var model: FileListModel
    @State private var selection: Set<String> = []
    @State private var error: ZiplineError?
    @State private var isAdding = false

    init(folderID: String, session: SessionManager, onAdded: @escaping (Int) async -> Void) {
        self.folderID = folderID
        self.session = session
        self.onAdded = onAdded
        // shortcut: filters out the folder's own files client-side, page by page (the server has no
        // "outside folder" filter); after pages that get filtered out entirely the view requests the next one itself.
        _model = State(initialValue: FileListModel { [session] query throws(ZiplineError) in
            guard let client = await session.client else { throw ZiplineError.cancelled }
            var page = try await client.files(query)
            page.page.removeAll { $0.folderId == folderID }
            return page
        })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let error {
                    ErrorBanner(error)
                        .padding(.horizontal, Theme.spacing)
                }
                FileGrid(model: model, selection: $selection) { _ in }
            }
            .overlay {
                if model.hasLoaded, model.files.isEmpty, !model.hasMore, !model.isLoading, model.error == nil {
                    EmptyStateView("No Files to Add", systemImage: "photo.on.rectangle")
                }
            }
            .refreshableWithHaptics { await model.refresh() }
            // On an empty (completely filtered-out) page there is no cell to trigger pagination.
            .task(id: model.hasLoaded && model.files.isEmpty && model.hasMore && !model.isLoading) {
                if model.hasLoaded, model.files.isEmpty, model.hasMore, !model.isLoading { await model.loadMore() }
            }
            .navigationTitle("Add Files")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { Task { await add() } }
                        .disabled(selection.isEmpty || isAdding)
                }
            }
        }
    }

    private func add() async {
        guard let client = session.client else { return }
        isAdding = true
        defer { isAdding = false }
        var added = 0
        do {
            // A single request: a file has one folder, so adding is a move.
            try await client.moveFiles(Array(selection), toFolder: folderID)
            added = selection.count
            error = nil
        } catch {
            self.error = error.logged()
        }
        if added > 0 { await onAdded(added) }
        if error == nil { dismiss() }
    }
}
