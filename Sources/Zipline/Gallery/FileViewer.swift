import QuickLook
import SwiftUI
import ZiplineKit
import ZiplineUI

/// Full-screen viewer. The top and bottom bars are the system toolbar,
/// so they are glass above the content by themselves; tapping the image hides and restores them.
struct FileViewer: View {
    let model: FileListModel
    @Bindable var actions: FileActions

    @Environment(\.dismiss) private var dismiss
    @State private var currentID: String?
    @State private var controlsHidden = false
    @State private var showsInfo = false
    @State private var editing: ZiplineFile?
    @State private var moving: ZiplineFile?
    @State private var deleting: ZiplineFile?
    @State private var previewURL: URL?
    @State private var downloadingID: String?
    /// Tokens of the unlocked password-protected files; they live only in memory, for the viewer's lifetime.
    @State private var accessTokens: [String: String] = [:]
    @State private var lockedIDs: Set<String> = []
    @State private var safeAreaInsets = EdgeInsets()
    private let initialID: String
    private let zoomNamespace: Namespace.ID?

    /// - Parameter zoomNamespace: the grid's namespace: the viewer zooms out of the opened cell and back into it.
    init(initialFile: ZiplineFile, model: FileListModel, actions: FileActions, zoomNamespace: Namespace.ID? = nil) {
        initialID = initialFile.id
        self.zoomNamespace = zoomNamespace
        self.model = model
        self.actions = actions
        _currentID = State(initialValue: initialFile.id)
    }

    private var current: ZiplineFile? {
        model.files.first { $0.id == currentID }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let client = actions.session.client {
                    FilePager(
                        model: model,
                        client: client,
                        currentID: $currentID,
                        accessTokens: accessTokens,
                        lockedIDs: lockedIDs,
                        markLocked: { lockedIDs.insert($0) },
                        contentInsets: safeAreaInsets,
                        downloadingID: downloadingID,
                        toggleControls: toggleControls,
                        openDocument: openInQuickLook,
                        unlock: unlock
                    )
                    // Not the keyboard area: the password page's error and button stay above it.
                    .ignoresSafeArea(.container)
                }
            }
            .onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: { safeAreaInsets = $0 }
            .navigationTitle(current?.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close, action: dismiss.callAsFunction)
                }
                if let current {
                    ToolbarItem(placement: .primaryAction) {
                        FileViewerMenu(
                            file: current,
                            isBusy: downloadingID != nil || isLocked(current),
                            saveToPhotos: { saveToPhotos(current) },
                            openElsewhere: { openInQuickLook(current) },
                            edit: { editing = current },
                            move: { moving = current }
                        )
                    }
                    FileViewerBottomBar(
                        file: current,
                        publicURL: actions.publicURL(for: current),
                        copyLink: { actions.copyLinks([current]) },
                        toggleFavorite: { toggleFavorite(current) },
                        showInfo: { showsInfo = true },
                        delete: { deleting = current }
                    )
                }
            }
            .toolbarVisibility(controlsHidden ? .hidden : .visible, for: .navigationBar, .bottomBar)
        }
        .preferredColorScheme(.dark)
        // After paging, zoom back into the current file's cell.
        .zoomTransition(sourceID: currentID ?? initialID, in: zoomNamespace)
        .toast($actions.toast)
        .sheet(isPresented: $showsInfo) {
            if let current, let client = actions.session.client {
                FileInfoSheet(file: current, client: client) { editing = current }
            }
        }
        .sheet(item: $editing) { file in
            if let client = actions.session.client {
                FileEditSheet(file: file, client: client, actions: actions)
            }
        }
        .sheet(item: $moving) { file in
            if let client = actions.session.client {
                MoveToFolderSheet(client: client) { folderID in
                    Task { await actions.move([file], toFolder: folderID) }
                }
            }
        }
        .confirmationDialog("Delete 1 file?", isPresented: $deleting.isPresent(), titleVisibility: .visible, presenting: deleting) { file in
            Button("Delete", role: .destructive) { delete(file) }
        } message: { _ in
            Text("The file will be permanently deleted.")
        }
        .sensoryFeedback(.warning, trigger: deleting?.id) { _, new in new != nil }
        .errorAlert($actions.errorMessage, isEnabled: editing == nil)
        .quickLookPreview($previewURL)
        .onChange(of: currentID) {
            loadMoreIfNeeded()
            // The bars can only be hidden and restored on an image: they must not stay hidden on other pages.
            if let current, current.kind != .image || isLocked(current) { controlsHidden = false }
        }
        // Password-protected file unlocked.
        .sensoryFeedback(.success, trigger: accessTokens.count) { old, new in new > old }
    }

    private func isLocked(_ file: ZiplineFile) -> Bool {
        (file.password == true || lockedIDs.contains(file.id)) && accessTokens[file.id] == nil
    }

    private func unlock(_ file: ZiplineFile, _ password: String) async -> String? {
        guard let client = actions.session.client else { return nil }
        do throws(ZiplineError) {
            accessTokens[file.id] = try await client.fileAccessToken(id: file.id, password: password)
            return nil
        } catch {
            return error.userMessage
        }
    }

    private func toggleControls() {
        Motion.animate { controlsHidden.toggle() }
    }

    private func loadMoreIfNeeded() {
        guard let currentID else { return }
        Task { await model.loadMoreIfNeeded(currentID: currentID) }
    }

    private func toggleFavorite(_ file: ZiplineFile) {
        Task { await actions.setFavorite([file], file.favorite != true) }
    }

    private func delete(_ file: ZiplineFile) {
        // After deletion the neighbouring page comes in; if no files are left, the viewer closes.
        let index = model.files.firstIndex { $0.id == file.id } ?? 0
        Task {
            guard await actions.delete([file]) else { return }
            if model.files.isEmpty {
                dismiss()
            } else {
                currentID = model.files[min(index, model.files.count - 1)].id
            }
        }
    }

    /// Download to temp, then QuickLook (from there it can be opened in other apps too).
    private func openInQuickLook(_ file: ZiplineFile) {
        download(file) { url in
            previewURL = url
        }
    }

    private func saveToPhotos(_ file: ZiplineFile) {
        download(file) { url in
            if let message = await PhotoSaver.save(url, isVideo: file.kind == .video) {
                actions.errorMessage = message
            } else {
                actions.toast = "Saved to Photos"
            }
        }
    }

    private func download(_ file: ZiplineFile, then handle: @escaping (URL) async -> Void) {
        guard downloadingID == nil, !isLocked(file), let client = actions.session.client else { return }
        downloadingID = file.id
        Task {
            defer { downloadingID = nil }
            do throws(ZiplineError) {
                await handle(try await FileDownloader.download(file, client: client, accessToken: accessTokens[file.id]))
            } catch {
                if case .api(_, 3018?, _) = error { lockedIDs.insert(file.id); return }
                if let shown = error.logged() { actions.errorMessage = shown.userMessage }
            }
        }
    }
}
