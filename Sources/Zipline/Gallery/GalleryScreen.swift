import SwiftUI
import ZiplineKit
import ZiplineUI

/// The gallery: a grid of the most recently uploaded files with search, filtering and bulk actions.
struct GalleryScreen: View {
    let session: SessionManager
    let services: AppServices

    @State private var model: FileListModel
    @State private var actions: FileActions
    @State private var criteria = GalleryCriteria()
    @State private var isSearching = false
    @State private var tags: [Tag] = []
    @State private var isSelecting = false
    @State private var selection: Set<String> = []
    @State private var opened: ZiplineFile?
    @State private var moving: FileBatch?
    @State private var deleting: FileBatch?
    @State private var upload = UploadFlowModel()
    /// An upload finished while the viewer was open: the refresh waits until it closes, otherwise
    /// the list would reset to page 1 and the viewer would lose the current file (from a later page).
    @State private var needsReload = false
    @Namespace private var zoom

    /// Files selected for one action (the sheet and the confirmation are bound to this).
    private struct FileBatch: Identifiable {
        let id = UUID()
        let files: [ZiplineFile]
    }

    init(session: SessionManager, services: AppServices) {
        self.session = session
        self.services = services
        // The client is always the current one: no new model is needed even after a token exchange.
        let model = FileListModel { [session] query throws(ZiplineError) in
            guard let client = await session.client else { throw ZiplineError.cancelled }
            return try await client.files(query)
        }
        _model = State(initialValue: model)
        _actions = State(initialValue: FileActions(session: session, services: services, model: model))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if isSearching && criteria.searchField == .tags {
                    TagChips(tags: tags, selection: $criteria.tagIDs)
                        .padding(.horizontal, Theme.spacing)
                        .padding(.bottom, Theme.smallSpacing)
                }
                FileGrid(model: model, selection: isSelecting ? $selection : nil, onOpen: open, zoomNamespace: zoom) { file in
                    FileContextMenu(
                        file: file,
                        actions: actions,
                        move: { moving = FileBatch(files: [file]) },
                        delete: { deleting = FileBatch(files: [file]) }
                    )
                }
            }
            .overlay { emptyState }
            .motion(Motion.smooth, value: showsEmptyState)
            .motion(Motion.snappy, value: criteria.searchField)
            .refreshableWithHaptics { await model.refresh() }
            .navigationTitle("Gallery")
            .navigationSubtitle(model.total.map { "\($0.counted("file"))" } ?? "")
            .searchable(text: $criteria.searchText, isPresented: $isSearching, prompt: "Search")
            .searchScopes($criteria.searchField, activation: .onSearchPresentation) {
                ForEach(FileSearchField.allCases, id: \.self) { field in
                    Text(GalleryCriteria.title(for: field)).tag(field)
                }
            }
            .toolbar {
                GalleryToolbar(criteria: $criteria, isSelecting: $isSelecting) {
                    UploadMenu(flow: upload)
                }
                if isSelecting {
                    BulkActionBar(
                        isEnabled: !selection.isEmpty && !actions.isWorking,
                        favorite: favoriteSelected,
                        move: { moving = FileBatch(files: selectedFiles) },
                        copyLinks: { actions.copyLinks(selectedFiles) },
                        delete: { deleting = FileBatch(files: selectedFiles) }
                    )
                }
            }
            .toolbarVisibility(isSelecting ? .hidden : .automatic, for: .tabBar)
        }
        // With the viewer open, it shows the toast (otherwise the haptic and VoiceOver would fire twice).
        .toast(opened == nil ? $actions.toast : .constant(nil))
        .uploadPresentations(upload, services: services)
        .fullScreenCover(item: $opened) { file in
            FileViewer(initialFile: file, model: model, actions: actions, zoomNamespace: zoom)
        }
        .sheet(item: $moving) { batch in
            if let client = session.client {
                MoveToFolderSheet(client: client) { folderID in
                    Task {
                        if await actions.move(batch.files, toFolder: folderID) { endSelection() }
                    }
                }
            }
        }
        .confirmationDialog(
            "Delete \((deleting?.files.count ?? 0).counted("file"))?",
            isPresented: $deleting.isPresent(),
            titleVisibility: .visible,
            presenting: deleting
        ) { batch in
            Button("Delete", role: .destructive) {
                Task {
                    if await actions.delete(batch.files) { endSelection() }
                }
            }
        } message: { _ in
            Text("This can't be undone.")
        }
        .sensoryFeedback(.warning, trigger: deleting?.id) { _, new in new != nil }
        .sensoryFeedback(.selection, trigger: criteria.filter)
        .sensoryFeedback(.selection, trigger: criteria.sort)
        // Dismissing the search also resets the field: that isn't a selection.
        .sensoryFeedback(.selection, trigger: criteria.searchField) { _, _ in isSearching }
        .sensoryFeedback(.selection, trigger: isSelecting) { _, new in new }
        // The viewer shows its own alert above this.
        .errorAlert($actions.errorMessage, isEnabled: opened == nil)
        .onChange(of: opened == nil) { _, isClosed in
            guard isClosed else { return }
            // The viewer's downloaded (QuickLook, Photos) temporary files are deleted when it closes.
            FileDownloader.removeAll()
            if needsReload { reload() }
        }
        .onChange(of: isSelecting) { selection = [] }
        .onChange(of: isSearching) { searchPresentationChanged() }
        .onChange(of: criteriaWithoutText) { applyCriteria() }
        .task(id: criteria.searchText) { await applySearchText() }
        .task(id: criteria.searchField) { await loadTagsIfNeeded() }
        .onChange(of: services.finishedUploadRounds) { reload() }
    }

    @ViewBuilder private var emptyState: some View {
        if showsEmptyState {
            if criteria == GalleryCriteria() {
                EmptyStateView(
                    "No Uploads Yet",
                    systemImage: "photo.on.rectangle",
                    message: "Upload with the + button, or share to Zipline from any app."
                )
            } else {
                ContentUnavailableView.search
            }
        }
    }

    private var showsEmptyState: Bool {
        model.hasLoaded && model.files.isEmpty && !model.isLoading && model.error == nil
    }

    private var selectedFiles: [ZiplineFile] {
        model.files.filter { selection.contains($0.id) }
    }

    /// The non-text criteria: these apply immediately, typing applies with a delay.
    private var criteriaWithoutText: GalleryCriteria {
        var copy = criteria
        copy.searchText = ""
        return copy
    }

    private func open(_ file: ZiplineFile) {
        opened = file
    }

    private func endSelection() {
        Motion.animate(Motion.snappy) { isSelecting = false }
    }

    /// If every selected file is a favorite, unfavorites them; otherwise favorites all of them.
    private func favoriteSelected() {
        let files = selectedFiles
        let allFavorite = files.allSatisfy { $0.favorite == true }
        Task {
            if await actions.setFavorite(files, !allFavorite) { endSelection() }
        }
    }

    private func applyCriteria() {
        model.query = criteria.apply(to: model.query)
    }

    private func applySearchText() async {
        // No request for every letter while typing.
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        applyCriteria()
    }

    private func searchPresentationChanged() {
        guard !isSearching else { return }
        criteria.searchText = ""
        criteria.tagIDs = []
        criteria.searchField = .name
    }

    private func loadTagsIfNeeded() async {
        guard criteria.searchField == .tags, tags.isEmpty, let client = session.client else { return }
        tags = (try? await client.tags()) ?? []
    }

    private func reload() {
        guard opened == nil else {
            needsReload = true
            return
        }
        needsReload = false
        Task { await model.refresh() }
    }
}
