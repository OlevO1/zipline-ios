import Foundation
import Synchronization
import XCTest
@testable import ZiplineKit

/// Scripted page loader: records the requested queries and lets the test decide what (and when) it answers.
private final class Loader: Sendable {
    private let recorded = Mutex<[FileQuery]>([])
    private let handler: @Sendable (FileQuery, Int) async throws(ZiplineError) -> FilePage

    /// The second parameter of `handler` is the request's index (from 0).
    init(_ handler: @escaping @Sendable (FileQuery, Int) async throws(ZiplineError) -> FilePage) {
        self.handler = handler
    }

    var queries: [FileQuery] { recorded.withLock { $0 } }

    func load(_ query: FileQuery) async throws(ZiplineError) -> FilePage {
        let index = recorded.withLock { queries in
            queries.append(query)
            return queries.count - 1
        }
        return try await handler(query, index)
    }
}

/// A manually opened gate for simulating a "slow request".
private final class Gate: Sendable {
    private let state = Mutex<(open: Bool, waiters: [CheckedContinuation<Void, Never>])>((false, []))

    func wait() async {
        await withCheckedContinuation { continuation in
            let resumeNow = state.withLock { state in
                if state.open { return true }
                state.waiters.append(continuation)
                return false
            }
            if resumeNow { continuation.resume() }
        }
    }

    func open() {
        let waiters = state.withLock { state in
            state.open = true
            defer { state.waiters = [] }
            return state.waiters
        }
        waiters.forEach { $0.resume() }
    }
}

@MainActor
final class FileListModelTests: XCTestCase {
    /// `count` files with `<prefix><n>` ids, decoded from JSON (the real model has no guaranteed memberwise init).
    private nonisolated static func page(_ prefix: String, count: Int = 50, total: Int = 120, pages: Int = 3) -> FilePage {
        let files = (0..<count).map { index in
            #"{"id":"\#(prefix)\#(index)","name":"\#(prefix)\#(index).png","type":"image/png","size":\#(index + 1),"createdAt":"2026-11-29T10:00:00Z"}"#
        }
        let json = #"{"page":[\#(files.joined(separator: ","))],"total":\#(total),"pages":\#(pages)}"#
        return try! ZiplineJSON.decoder.decode(FilePage.self, from: Data(json.utf8))
    }

    /// Answers based on the requested page number: files of page `n` get `p<n>-<i>` ids.
    private nonisolated static func pagedLoader(pages: Int = 3) -> Loader {
        Loader { query, _ in page("p\(query.page)-", pages: pages) }
    }

    private func makeModel(_ loader: Loader, query: FileQuery = FileQuery()) -> FileListModel {
        FileListModel(query: query) { query throws(ZiplineError) in try await loader.load(query) }
    }

    func testFirstLoad() async {
        let loader = Self.pagedLoader()
        let model = makeModel(loader)
        XCTAssertTrue(model.files.isEmpty)

        await model.refresh()

        XCTAssertEqual(model.files.map(\.id), Self.page("p1-").page.map(\.id))
        XCTAssertEqual(model.total, 120)
        XCTAssertFalse(model.isLoading)
        XCTAssertTrue(model.hasMore)
        XCTAssertNil(model.error)
        XCTAssertEqual(loader.queries.map(\.page), [1])
    }

    func testSinglePageHasNoMore() async {
        let model = makeModel(Self.pagedLoader(pages: 1))
        await model.refresh()
        XCTAssertFalse(model.hasMore)
    }

    func testPagingAppends() async {
        let loader = Self.pagedLoader()
        let model = makeModel(loader)
        await model.refresh()

        await model.loadMoreIfNeeded(currentID: "p1-10")      // not one of the last 10
        XCTAssertEqual(loader.queries.count, 1)

        await model.loadMoreIfNeeded(currentID: "p1-45")      // one of the last 10
        XCTAssertEqual(loader.queries.map(\.page), [1, 2])
        XCTAssertEqual(model.files.count, 100)
        XCTAssertEqual(model.files.last?.id, "p2-49")
        XCTAssertTrue(model.hasMore)

        await model.loadMoreIfNeeded(currentID: "p2-49")
        XCTAssertEqual(model.files.count, 150)
        XCTAssertFalse(model.hasMore)

        await model.loadMoreIfNeeded(currentID: "p3-49")      // no more requests after the last page
        XCTAssertEqual(loader.queries.map(\.page), [1, 2, 3])
    }

    func testPagingSkipsFilesAlreadyLoaded() async {
        // A new upload arrived during paging: the end of page 1 repeats at the start of page 2.
        let loader = Loader { query, _ in
            query.page == 1 ? Self.page("a", count: 50, pages: 2) : Self.page("a", count: 60, pages: 2)
        }
        let model = makeModel(loader)
        await model.refresh()
        await model.loadMoreIfNeeded(currentID: "a49")
        XCTAssertEqual(model.files.count, 60)
        XCTAssertEqual(Set(model.files.map(\.id)).count, 60)
    }

    func testNoDuplicateConcurrentLoads() async {
        let gate = Gate()
        let loader = Loader { query, index in
            if index == 1 { await gate.wait() }
            return Self.page("p\(query.page)-")
        }
        let model = makeModel(loader)
        await model.refresh()

        async let first: Void = model.loadMoreIfNeeded(currentID: "p1-49")
        async let second: Void = model.loadMoreIfNeeded(currentID: "p1-48")
        await Task.yield()
        gate.open()
        _ = await (first, second)

        XCTAssertEqual(loader.queries.map(\.page), [1, 2])
        XCTAssertEqual(model.files.count, 100)
    }

    func testStaleResponseIgnored() async {
        let gate = Gate()
        let loader = Loader { query, _ in
            if query.search == nil {
                await gate.wait()                               // request 1 (without search) is slow
                return Self.page("old-", total: 120)
            }
            return Self.page("new-", count: 3, total: 3, pages: 1)
        }
        let model = makeModel(loader)

        let slow = Task { await model.refresh() }
        await Task.yield()
        model.query.search = FileSearch(field: .name, text: "cat")
        await model.reloadTask?.value
        XCTAssertEqual(model.files.map(\.id), ["new-0", "new-1", "new-2"])

        gate.open()                                             // the old response arrives now
        await slow.value

        XCTAssertEqual(model.files.map(\.id), ["new-0", "new-1", "new-2"])
        XCTAssertEqual(model.total, 3)
        XCTAssertFalse(model.hasMore)
        XCTAssertFalse(model.isLoading)
    }

    func testErrorStopsLoading() async {
        let failure = ZiplineError.network("offline")
        let loader = Loader { query, index throws(ZiplineError) in
            if index == 0 { return Self.page("p1-") }
            throw failure
        }
        let model = makeModel(loader)
        await model.refresh()

        await model.loadMoreIfNeeded(currentID: "p1-49")

        XCTAssertEqual(model.error, failure)
        XCTAssertFalse(model.isLoading)
        XCTAssertEqual(model.files.count, 50)

        await model.refresh()                                   // "Try Again" fails too: the list stays
        XCTAssertEqual(model.error, failure)
        XCTAssertEqual(model.files.count, 50)
    }

    func testErrorClearsOnSuccessfulRetry() async {
        let loader = Loader { _, index throws(ZiplineError) in
            if index == 0 { throw ZiplineError.network("offline") }
            return Self.page("p1-")
        }
        let model = makeModel(loader)
        await model.refresh()
        XCTAssertNotNil(model.error)
        await model.refresh()
        XCTAssertNil(model.error)
        XCTAssertEqual(model.files.count, 50)
    }

    func testCancelledLoadIsNotAnError() async {
        let model = makeModel(Loader { _, _ throws(ZiplineError) in throw ZiplineError.cancelled })
        await model.refresh()
        XCTAssertNil(model.error)
        XCTAssertFalse(model.isLoading)
    }

    func testRefreshResets() async {
        let counter = Mutex(0)
        let loader = Loader { query, _ in
            let round = counter.withLock { value in
                if query.page == 1 { value += 1 }
                return value
            }
            return Self.page("r\(round)p\(query.page)-")
        }
        let model = makeModel(loader)
        await model.refresh()
        await model.loadMoreIfNeeded(currentID: "r1p1-49")
        await model.loadMoreIfNeeded(currentID: "r1p2-49")
        XCTAssertEqual(model.files.count, 150)

        await model.refresh()

        XCTAssertEqual(loader.queries.last?.page, 1)
        XCTAssertEqual(model.files.map(\.id), Self.page("r2p1-").page.map(\.id))
        XCTAssertTrue(model.hasMore)

        await model.loadMoreIfNeeded(currentID: "r2p1-49")     // paging restarts from page 1
        XCTAssertEqual(loader.queries.last?.page, 2)
    }

    /// No empty state until the first load (otherwise "No Uploads Yet" would flash).
    func testHasLoadedAfterFirstLoad() async {
        let model = makeModel(Self.pagedLoader())
        XCTAssertFalse(model.hasLoaded)
        await model.refresh()
        XCTAssertTrue(model.hasLoaded)

        let failing = makeModel(Loader { _, _ throws(ZiplineError) in throw .network("offline") })
        await failing.refresh()
        XCTAssertTrue(failing.hasLoaded)
    }

    /// After a bulk delete the remaining cells have already appeared: the model reloads by itself if few are left.
    func testBulkRemoveReloadsWhenFewLeft() async throws {
        let loader = Self.pagedLoader()
        let model = makeModel(loader)
        await model.refresh()
        model.remove(ids: Set(model.files.prefix(10).map(\.id)))
        XCTAssertEqual(loader.queries.count, 1, "40 left: scrolling pages further")

        model.remove(ids: Set(model.files.prefix(30).map(\.id)))
        for _ in 0..<400 where loader.queries.count < 2 { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(loader.queries.map(\.page), [1, 1])
    }

    /// After a page filtered out entirely on the client there is no cell that would page: the view asks for the next one with this.
    func testLoadMoreWithoutVisibleRows() async {
        let loader = Self.pagedLoader()
        let model = makeModel(loader)
        await model.refresh()
        await model.loadMore()
        XCTAssertEqual(loader.queries.map(\.page), [1, 2])
        await model.loadMore()
        await model.loadMore()
        XCTAssertEqual(loader.queries.map(\.page), [1, 2, 3], "no more requests after the last page")
    }

    func testRemoveAndReplace() async throws {
        let model = makeModel(Self.pagedLoader())
        await model.refresh()

        model.remove(ids: ["p1-0", "p1-1", "no-such-id"])
        XCTAssertEqual(model.files.count, 48)
        XCTAssertEqual(model.files.first?.id, "p1-2")
        XCTAssertEqual(model.total, 118)

        let json = #"{"id":"p1-2","name":"renamed.png","type":"image/png","size":7,"createdAt":"2026-11-29T10:00:00Z"}"#
        let renamed = try ZiplineJSON.decoder.decode(ZiplineFile.self, from: Data(json.utf8))
        model.replace(renamed)
        XCTAssertEqual(model.files.first?.name, "renamed.png")
        XCTAssertEqual(model.files.count, 48)
        XCTAssertEqual(model.total, 118)

        let unknownJSON = #"{"id":"ismeretlen","name":"x.png","type":"image/png","size":7,"createdAt":"2026-11-29T10:00:00Z"}"#
        model.replace(try ZiplineJSON.decoder.decode(ZiplineFile.self, from: Data(unknownJSON.utf8)))
        XCTAssertEqual(model.files.count, 48)                   // unknown id: not added
    }

    /// The server's PATCH response omits the `password` flag: replacing must not lose the lock.
    func testReplaceKeepsKnownPasswordFlag() async throws {
        let model = makeModel(Self.pagedLoader())
        await model.refresh()
        var locked = model.files[0]
        locked.password = true
        model.replace(locked)

        var renamed = locked
        renamed.name = "renamed.png"
        renamed.password = nil
        model.replace(renamed)
        XCTAssertEqual(model.files[0].name, "renamed.png")
        XCTAssertEqual(model.files[0].password, true)

        renamed.password = false                                 // after removing the password we know from the patch
        model.replace(renamed)
        XCTAssertEqual(model.files[0].password, false)
    }

    /// The PATCH / `file(id:)` response has no `url` either: the relative link stays while the name is unchanged.
    func testReplaceKeepsURLWhileNameUnchanged() async throws {
        let json = #"{"page":[{"id":"a","name":"a.png","type":"image/png","size":1,"createdAt":"2026-11-29T10:00:00Z","url":"/i/a.png"}],"total":1,"pages":1}"#
        let page = try ZiplineJSON.decoder.decode(FilePage.self, from: Data(json.utf8))
        let model = FileListModel { _ throws(ZiplineError) in page }
        await model.refresh()

        let favorited = #"{"id":"a","name":"a.png","type":"image/png","size":1,"createdAt":"2026-11-29T10:00:00Z","favorite":true}"#
        model.replace(try ZiplineJSON.decoder.decode(ZiplineFile.self, from: Data(favorited.utf8)))
        XCTAssertEqual(model.files.first?.favorite, true)
        XCTAssertEqual(model.files.first?.url, "/i/a.png")

        // After renaming, the old relative link is no longer valid: it isn't kept.
        let renamed = #"{"id":"a","name":"b.png","type":"image/png","size":1,"createdAt":"2026-11-29T10:00:00Z"}"#
        model.replace(try ZiplineJSON.decoder.decode(ZiplineFile.self, from: Data(renamed.utf8)))
        XCTAssertEqual(model.files.first?.name, "b.png")
        XCTAssertNil(model.files.first?.url)
    }

    func testQueryChangeResetsPage() async {
        let loader = Self.pagedLoader()
        let model = makeModel(loader)
        await model.refresh()
        await model.loadMoreIfNeeded(currentID: "p1-49")
        XCTAssertEqual(loader.queries.last?.page, 2)

        model.query.sort = .size
        await model.reloadTask?.value

        XCTAssertEqual(loader.queries.last?.page, 1)
        XCTAssertEqual(loader.queries.last?.sort, .size)
        XCTAssertEqual(model.query.page, 1)
        XCTAssertEqual(model.files.count, 50)
    }

    func testSettingAnEqualQueryDoesNotReload() async {
        let loader = Self.pagedLoader()
        let model = makeModel(loader)
        await model.refresh()
        model.query = model.query
        await model.reloadTask?.value
        XCTAssertEqual(loader.queries.count, 1)
    }
}
