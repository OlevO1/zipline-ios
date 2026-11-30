import SwiftUI
import ZiplineKit
import ZiplineUI

struct FolderDetailView: View {
    @Environment(\.dismiss) private var dismiss
    private let session: SessionManager

    @State private var folder: Folder
    @State private var children: [Folder] = []
    @State private var model: FileListModel
    @State private var actions: FileActions
    @State private var isPublic: Bool
    @State private var allowUploads: Bool
    @State private var error: ZiplineError?
    @State private var opened: ZiplineFile?
    @State private var newName = ""
    @State private var showsRename = false
    @State private var showsMove = false
    @State private var showsAddFiles = false
    @State private var showsDelete = false
    @State private var showsExport = false
    @Namespace private var zoom

    init(folder: Folder, session: SessionManager, services: AppServices) {
        self.session = session
        _folder = State(initialValue: folder)
        _isPublic = State(initialValue: folder.isPublic ?? false)
        _allowUploads = State(initialValue: folder.allowUploads ?? false)
        var query = FileQuery()
        query.folderID = folder.id
        // The client always comes from the session: no new model is needed even after a token exchange.
        let model = FileListModel(query: query) { [session] query throws(ZiplineError) in
            guard let client = await session.client else { throw ZiplineError.cancelled }
            return try await client.files(query)
        }
        _model = State(initialValue: model)
        _actions = State(initialValue: FileActions(session: session, services: services, model: model))
    }

    var body: some View {
        ScrollView {
            if let error {
                ErrorBanner(error)
                    .padding(.horizontal, Theme.spacing)
            }
            if !children.isEmpty {
                SubfolderList(folders: children)
            }
            FileGrid(model: model, onOpen: { opened = $0 }, zoomNamespace: zoom) { file in
                Button("Remove from Folder", systemImage: "folder.badge.minus") {
                    Task { await remove(file) }
                }
            }
        }
        .overlay {
            if model.hasLoaded, children.isEmpty, model.files.isEmpty, !model.isLoading, model.error == nil {
                EmptyStateView("Empty Folder", systemImage: "folder")
            }
        }
        .refreshableWithHaptics {
            await loadChildren()
            await model.refresh()
        }
        .motion(Motion.smooth, value: children.map(\.id))
        .motion(Motion.smooth, value: model.isLoading)
        .sensoryFeedback(.selection, trigger: isPublic)
        .sensoryFeedback(.selection, trigger: allowUploads)
        .navigationTitle(folder.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu("More", systemImage: "ellipsis") {
                    Toggle("Public", systemImage: "globe", isOn: $isPublic)
                    Toggle("Allow Uploads", systemImage: "tray.and.arrow.down", isOn: $allowUploads)
                    if isPublic, let url = session.client?.publicFolderURL(id: folder.id) {
                        // Not CopyLinkButton: the toolbar menu doesn't receive `.toast`'s ToastCenter, so the toast didn't appear.
                        Button("Copy Link", systemImage: "link") {
                            UIPasteboard.general.url = url
                            actions.toast = Formatters.copiedLinks(1)
                        }
                        ShareLink("Share", item: url)
                    }
                    Divider()
                    Button("Add Files…", systemImage: "plus.rectangle.on.folder") { showsAddFiles = true }
                    Button("Rename", systemImage: "pencil", action: startRename)
                    Button("Move…", systemImage: "folder") { showsMove = true }
                    Button("Export as ZIP", systemImage: "doc.zipper") { showsExport = true }
                    Divider()
                    Button("Delete", systemImage: "trash", role: .destructive) { showsDelete = true }
                }
            }
        }
        .onChange(of: isPublic) { _, new in
            if new != (folder.isPublic ?? false) { Task { await update(FolderPatch(isPublic: new)) } }
        }
        .onChange(of: allowUploads) { _, new in
            if new != (folder.allowUploads ?? false) { Task { await update(FolderPatch(allowUploads: new)) } }
        }
        .alert("Rename", isPresented: $showsRename) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Save") { Task { await update(FolderPatch(name: trimmedNewName)) } }
                .disabled(trimmedNewName.isEmpty)
        }
        .fullScreenCover(item: $opened) { file in
            FileViewer(initialFile: file, model: model, actions: actions, zoomNamespace: zoom)
        }
        .sheet(isPresented: $showsMove) {
            FolderMoveSheet(folder: folder) { folder = $0 }
        }
        .sheet(isPresented: $showsAddFiles) {
            AddFilesSheet(folderID: folder.id, session: session) { count in
                actions.toast = "\(count.counted("file")) added"
                await model.refresh()
            }
        }
        .sheet(isPresented: $showsExport) {
            if let client = session.client {
                DownloadShareSheet(request: client.folderExportRequest(id: folder.id),
                                   filename: "\(folder.name).zip", progressTitle: "Preparing ZIP…")
            }
        }
        .modifier(FolderDeleteDialog(folder: folder, isPresented: $showsDelete) { action in
            Task { await delete(action) }
        })
        // The viewer shows its own alert above this (as in the gallery).
        .errorAlert($actions.errorMessage, isEnabled: opened == nil)
        .toast(opened == nil ? $actions.toast : .constant(nil))
        // The viewer's downloaded (QuickLook, Photos) temporary files are deleted when it closes, as in the gallery.
        .onChange(of: opened == nil) { _, isClosed in
            if isClosed { FileDownloader.removeAll() }
        }
        .task { await loadChildren() }
    }

    private var trimmedNewName: String { newName.trimmingCharacters(in: .whitespaces) }

    private func startRename() {
        newName = folder.name
        showsRename = true
    }

    private func loadChildren() async {
        guard let client = session.client else { return }
        do {
            children = try await client.folders(parentID: folder.id)
            error = nil
        } catch {
            self.error = error.logged()
        }
    }

    /// The toggles switch optimistically; on error they revert to the server's state.
    private func update(_ patch: FolderPatch) async {
        guard let client = session.client else { return }
        do {
            folder = try await client.updateFolder(id: folder.id, patch)
            error = nil
        } catch {
            self.error = error.logged()
        }
        isPublic = folder.isPublic ?? false
        allowUploads = folder.allowUploads ?? false
    }

    private func remove(_ file: ZiplineFile) async {
        guard let client = session.client else { return }
        do {
            try await client.removeFile(file.id, fromFolder: folder.id)
            Motion.animate { model.remove(ids: [file.id]) }
            error = nil
        } catch {
            self.error = error.logged()
        }
    }

    private func delete(_ action: FolderChildrenAction) async {
        guard let client = session.client else { return }
        do {
            try await client.deleteFolder(id: folder.id, children: action,
                                          targetFolderID: action == .folder ? folder.parentId : nil)
            dismiss()
        } catch {
            self.error = error.logged()
        }
    }
}
