import Foundation
import Observation

/// Paginated file list (gallery, folder). Fetches get a generation number: stale responses are dropped.
@MainActor @Observable public final class FileListModel {
    public init(query: FileQuery = FileQuery(), load: @escaping @Sendable (FileQuery) async throws(ZiplineError) -> FilePage) {
        var query = query
        query.page = 1
        storedQuery = query
        loadPage = load
    }

    /// Setting it reloads from page 1 (the response of an in-flight request is dropped).
    /// The `page` field is managed by the model: from outside it is always 1.
    public var query: FileQuery {
        get { storedQuery }
        set {
            var query = newValue
            query.page = 1
            guard query != storedQuery else { return }
            storedQuery = query
            reloadTask?.cancel()
            reloadTask = Task { await self.refresh() }
        }
    }

    public private(set) var files: [ZiplineFile] = []
    public private(set) var isLoading = false
    /// The first load has finished (the empty state is shown only after this).
    public private(set) var hasLoaded = false
    public private(set) var error: ZiplineError?
    public private(set) var hasMore = false
    public private(set) var total: Int?

    public func refresh() async {
        await load(page: 1)
    }

    /// Loads the next page when one of the last 10 items is reached.
    public func loadMoreIfNeeded(currentID: String) async {
        guard files.suffix(10).contains(where: { $0.id == currentID }) else { return }
        await loadMore()
    }

    /// The next page, if any (e.g. after a page that was filtered out entirely on the client).
    public func loadMore() async {
        guard hasMore, !isLoading else { return }
        await load(page: loadedPage + 1)
    }

    public func remove(ids: Set<String>) {
        let before = files.count
        files.removeAll { ids.contains($0.id) }
        if let total { self.total = max(0, total - (before - files.count)) }
        // The remaining cells have already appeared, so paging wouldn't start by itself; deleting also shifted the pages.
        if hasMore, !isLoading, files.count < storedQuery.perPage / 2 { Task { await refresh() } }
    }

    /// In the `file(id:)` and PATCH responses the server omits the `password` flag (fileColumns: password: false)
    /// and `url`; whatever is missing keeps the value from the list (`url` only if the name is unchanged).
    public func replace(_ file: ZiplineFile) {
        guard let index = files.firstIndex(where: { $0.id == file.id }) else { return }
        let old = files[index]
        var file = file
        if file.password == nil { file.password = old.password }
        if file.url == nil, file.name == old.name { file.url = old.url }
        files[index] = file
    }

    /// The reload started by setting `query` (tests wait on this).
    private(set) var reloadTask: Task<Void, Never>?

    private var storedQuery: FileQuery
    private var loadedPage = 0
    private var generation = 0
    private let loadPage: @Sendable (FileQuery) async throws(ZiplineError) -> FilePage

    private func load(page: Int) async {
        generation += 1
        let generation = generation
        var query = storedQuery
        query.page = page
        isLoading = true

        do throws(ZiplineError) {
            let result = try await loadPage(query)
            guard generation == self.generation else { return }   // a newer request has started in the meantime
            if page == 1 {
                files = result.page
            } else {
                // A new upload arriving during paging shifts the pages: what we already have isn't added again.
                let known = Set(files.map(\.id))
                files += result.page.filter { !known.contains($0.id) }
            }
            loadedPage = page
            total = result.total
            hasMore = result.pages.map { page < $0 } ?? (result.page.count >= query.perPage)
            error = nil
            hasLoaded = true
        } catch {
            guard generation == self.generation else { return }
            if error != .cancelled {
                self.error = error
                hasLoaded = true
            }
        }
        isLoading = false
    }
}
