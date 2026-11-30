import SwiftUI
import ZiplineKit
import ZiplineUI

struct LinksRootView: View {
    @Environment(SessionManager.self) private var session
    @Environment(AppServices.self) private var services
    @State private var urls: [ShortURL] = []
    @State private var swipeCommits = 0
    @State private var searchText = ""
    @State private var scope = ShortURLSearchField.destination
    @State private var error: ZiplineError?
    @State private var isLoading = true
    @State private var editing: ShortURL?
    @State private var showsNew = false
    @State private var toast: String?

    init() {}

    var body: some View {
        NavigationStack {
            List {
                if let error {
                    ErrorBanner(error) { Task { await load() } }
                }
                ForEach(urls) { url in
                    Button {
                        editing = url
                    } label: {
                        ShortURLRow(url: url)
                    }
                    .tint(.primary)
                    .swipeActions {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            Task { await delete(url) }
                        }
                        Button("Copy", systemImage: "doc.on.doc") { copy(url) }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .overlay {
                if urls.isEmpty, error == nil {
                    if isLoading {
                        ProgressView()
                    } else if searchText.isEmpty {
                        EmptyStateView("No Short Links Yet", systemImage: "link")
                    } else {
                        ContentUnavailableView.search(text: searchText)
                    }
                }
            }
            .navigationTitle("Links")
            .motion(Motion.smooth, value: urls.map(\.id))
            .motion(Motion.smooth, value: isLoading)
            .sensoryFeedback(.commit, trigger: swipeCommits)
            .sensoryFeedback(.selection, trigger: scope)
            .searchable(text: $searchText, prompt: "Search")
            .searchScopes($scope) {
                Text("Destination").tag(ShortURLSearchField.destination)
                Text("Short Name").tag(ShortURLSearchField.vanity)
                Text("Code").tag(ShortURLSearchField.code)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("New Link", systemImage: "plus") { showsNew = true }
                }
            }
            .sheet(isPresented: $showsNew) {
                ShortURLEditor(existing: nil) { created in
                    copy(created)
                    await load()
                } onDeleted: {}
            }
            .sheet(item: $editing) { url in
                ShortURLEditor(existing: url) { _ in
                    await load()
                } onDeleted: {
                    await load()
                }
            }
            .refreshableWithHaptics { await load() }
            .task(id: [scope.rawValue, searchText]) { await search() }
            .toast($toast)
        }
    }

    /// 300 ms debounce; `.task(id:)` cancels the old search, so its response is discarded.
    private func search() async {
        if !searchText.isEmpty {
            try? await Task.sleep(for: .milliseconds(300))
            if Task.isCancelled { return }
        }
        await load()
    }

    private func load() async {
        guard let client = session.client else { return }
        do {
            let result = try await client.shortURLs(field: scope, query: searchText.isEmpty ? nil : searchText)
            if Task.isCancelled { return }
            urls = result
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.logged()
        }
        isLoading = false
    }

    private func delete(_ url: ShortURL) async {
        swipeCommits += 1
        guard let client = session.client else { return }
        do {
            try await client.deleteShortURL(id: url.id)
            urls.removeAll { $0.id == url.id }
        } catch {
            self.error = error.logged()
        }
    }

    private func copy(_ url: ShortURL) {
        guard let client = session.client else { return }
        UIPasteboard.general.url = client.publicURL(for: url, routes: services.webSettings)
        toast = "Link copied"
    }
}
