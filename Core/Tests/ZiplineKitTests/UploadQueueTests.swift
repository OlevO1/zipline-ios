import Foundation
import Synchronization
import XCTest
@testable import ZiplineKit

/// Every request stops until the test releases it by hand (`release`). Cancelling the Task releases it with `.cancelled`.
final class GatedTransport: HTTPTransport {
    private struct Waiting { let name: String; let continuation: CheckedContinuation<Result<HTTPResponse, ZiplineError>, Never> }
    private let waiting = Mutex<[UUID: Waiting]>([:])
    private let seen = Mutex<[String]>([])
    private let peak = Mutex((now: 0, max: 0))

    var inFlight: [String] { waiting.withLock { $0.values.map(\.name).sorted() } }
    var requestedNames: [String] { seen.withLock { $0 } }
    var maxInFlight: Int { peak.withLock { $0.max } }

    func send(_ request: HTTPRequest, baseURL: URL, progress: ProgressHandler?) async throws(ZiplineError) -> HTTPResponse {
        guard case .file(let url, _) = request.body, let body = try? String(contentsOf: url, encoding: .isoLatin1),
              let name = body.firstMatch(of: /filename="([^"]+)"/)?.1 else { throw .decoding("no file name") }
        let length = Int64(body.utf8.count)
        progress?(length / 2, length)
        let key = UUID()
        seen.withLock { $0.append(String(name)) }
        peak.withLock { $0.now += 1; $0.max = max($0.max, $0.now) }
        defer { peak.withLock { $0.now -= 1 } }
        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                waiting.withLock { $0[key] = Waiting(name: String(name), continuation: continuation) }
            }
        } onCancel: {
            waiting.withLock { $0.removeValue(forKey: key) }?.continuation.resume(returning: .failure(.cancelled))
        }
        return try result.get()
    }

    func release(_ name: String, _ result: Result<HTTPResponse, ZiplineError>? = nil) {
        let entry = waiting.withLock { map -> Waiting? in
            guard let key = map.first(where: { $0.value.name == name })?.key else { return nil }
            return map.removeValue(forKey: key)
        }
        entry?.continuation.resume(returning: result ?? .success(FixtureTransport.json(200,
            #"{"files":[{"id":"\#(name)","name":"\#(name)","type":"text/plain","url":"https://h/u/\#(name)"}]}"#)))
    }
}

@MainActor
final class UploadQueueTests: XCTestCase {
    private var dir: URL!
    private var transport: GatedTransport!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("UploadQueueTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        transport = GatedTransport()
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func queue(maxConcurrent: Int = 2) -> UploadQueue {
        let client = ZiplineClient(server: URL(string: "https://h")!, token: "T", transport: transport,
                                   clientInfo: ClientInfo(device: "iPhone", appVersion: "1.0.0"))
        let uploader = Uploader(client: client, chunks: .fallback, retry: RetryPolicy(sleep: { _ in }),
                                tempDirectory: dir.appendingPathComponent("tmp"))
        return UploadQueue(uploader: uploader, maxConcurrent: maxConcurrent)
    }

    private func sources(_ count: Int) throws -> [UploadSource] {
        try (1...count).map { i in
            let url = dir.appendingPathComponent("f\(i).txt")
            try Data("hello".utf8).write(to: url)
            return UploadSource(fileURL: url, filename: "f\(i).txt", mimeType: "text/plain", size: 5)
        }
    }

    /// Waits until the condition holds (max. 5 s), letting the MainActor run freely meanwhile.
    private func eventually(_ what: String, _ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
        for _ in 0..<1000 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTFail("not met:\(what)", file: file, line: line)
    }

    private func count(_ q: UploadQueue, _ predicate: (UploadJob.State) -> Bool) -> Int {
        q.jobs.filter { predicate($0.state) }.count
    }

    private static func isUploading(_ s: UploadJob.State) -> Bool { if case .uploading = s { true } else { false } }

    func testMaxTwoConcurrent() async throws {
        let q = queue()
        q.enqueue(try sources(5), options: UploadOptions())
        try await eventually("2 running") { transport.inFlight.count == 2 }
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(transport.inFlight.count, 2)
        XCTAssertEqual(count(q, Self.isUploading), 2)
        XCTAssertEqual(count(q) { $0 == .waiting }, 3)
        XCTAssertTrue(q.isRunning)

        for i in 1...5 {
            try await eventually("f\(i) running") { transport.inFlight.contains("f\(i).txt") }
            transport.release("f\(i).txt")
        }
        await q.waitUntilIdle()
        XCTAssertEqual(transport.maxInFlight, 2)
        // arrival order of requests started in parallel isn't deterministic; the queue starts them FIFO
        let names = transport.requestedNames
        XCTAssertEqual(names.count, 5)
        XCTAssertEqual(Set(names.prefix(2)), ["f1.txt", "f2.txt"])
        XCTAssertEqual(Set(names), ["f1.txt", "f2.txt", "f3.txt", "f4.txt", "f5.txt"])
    }

    func testStatesToDone() async throws {
        let q = queue()
        q.enqueue(try sources(2), options: UploadOptions())
        XCTAssertEqual(q.jobs.count, 2)
        try await eventually("2 running") { transport.inFlight.count == 2 }
        try await eventually("progress visible") {
            q.jobs.allSatisfy { if case .uploading(let sent, let total) = $0.state { sent > 0 && total == 5 } else { false } }
        }
        transport.release("f2.txt")
        try await eventually("f2 done") { if case .done = q.jobs[1].state { true } else { false } }
        transport.release("f1.txt")
        await q.waitUntilIdle()
        guard case .done(let file) = q.jobs[0].state else { return XCTFail("\(q.jobs[0].state)") }
        XCTAssertEqual(file.id, "f1.txt")
        XCTAssertEqual(q.finishedLinks, [URL(string: "https://h/u/f1.txt")!, URL(string: "https://h/u/f2.txt")!])
        XCTAssertFalse(q.isRunning)
    }

    func testFailedThenRetry() async throws {
        let q = queue()
        q.enqueue(try sources(1), options: UploadOptions())
        try await eventually("running") { transport.inFlight.count == 1 }
        transport.release("f1.txt", .success(FixtureTransport.json(400, #"{"error":"Quota exceeded","code":5002,"statusCode":400}"#)))
        await q.waitUntilIdle()
        guard case .failed(let error) = q.jobs[0].state, case .api(400, 5002, _) = error else { return XCTFail("\(q.jobs[0].state)") }

        q.retry(q.jobs[0].id)
        XCTAssertTrue(q.isRunning)
        try await eventually("running again") { transport.inFlight.count == 1 }
        transport.release("f1.txt")
        await q.waitUntilIdle()
        guard case .done = q.jobs[0].state else { return XCTFail("\(q.jobs[0].state)") }
    }

    func testCancelWaiting() async throws {
        let q = queue(maxConcurrent: 1)
        q.enqueue(try sources(2), options: UploadOptions())
        try await eventually("f1 running") { transport.inFlight == ["f1.txt"] }
        XCTAssertEqual(q.jobs[1].state, .waiting)
        q.cancel(q.jobs[1].id)
        XCTAssertEqual(q.jobs[1].state, .cancelled)
        transport.release("f1.txt")
        await q.waitUntilIdle()
        XCTAssertEqual(transport.requestedNames, ["f1.txt"])
        guard case .done = q.jobs[0].state else { return XCTFail("\(q.jobs[0].state)") }
        XCTAssertEqual(q.jobs[1].state, .cancelled)
    }

    func testCancelRunning() async throws {
        let q = queue()
        q.enqueue(try sources(2), options: UploadOptions())
        try await eventually("2 running") { transport.inFlight.count == 2 }
        q.cancel(q.jobs[0].id)
        XCTAssertEqual(q.jobs[0].state, .cancelled)
        try await eventually("f1's request was cancelled") { transport.inFlight == ["f2.txt"] }
        XCTAssertTrue(Self.isUploading(q.jobs[1].state))
        transport.release("f2.txt")
        await q.waitUntilIdle()
        XCTAssertEqual(q.jobs[0].state, .cancelled)
        guard case .done = q.jobs[1].state else { return XCTFail("\(q.jobs[1].state)") }
        XCTAssertEqual(q.finishedLinks, [URL(string: "https://h/u/f2.txt")!])
    }

    func testWaitUntilIdle() async throws {
        let q = queue()
        await q.waitUntilIdle()   // returns immediately with an empty queue
        q.enqueue(try sources(1), options: UploadOptions())
        let returned = Locked(false)
        let waiter = Task { @MainActor in
            await q.waitUntilIdle()
            returned.update { $0 = true }
        }
        try await eventually("running") { transport.inFlight.count == 1 }
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertFalse(returned.value)
        transport.release("f1.txt")
        await waiter.value
        XCTAssertTrue(returned.value)
        XCTAssertFalse(q.isRunning)
    }

    func testClearFinished() async throws {
        let q = queue(maxConcurrent: 3)
        q.enqueue(try sources(3), options: UploadOptions())
        try await eventually("3 running") { transport.inFlight.count == 3 }
        transport.release("f1.txt")
        transport.release("f2.txt", .success(FixtureTransport.json(400, #"{"error":"x","code":5002,"statusCode":400}"#)))
        q.cancel(q.jobs[2].id)
        await q.waitUntilIdle()
        q.clearFinished()
        XCTAssertEqual(q.jobs.map(\.source.filename), ["f2.txt"])
        guard case .failed = q.jobs[0].state else { return XCTFail("\(q.jobs[0].state)") }
    }

    func testProgressThrottle() {
        let throttle = ProgressThrottle(interval: .milliseconds(100))
        let emitted = (0..<1000).filter { throttle.shouldEmit(sent: Int64($0), total: 1000) }.count
        XCTAssertLessThanOrEqual(emitted, 2)   // the first, and at most one more if the loop takes longer than 100 ms
        XCTAssertTrue(throttle.shouldEmit(sent: 1000, total: 1000), "100% always passes")
    }

    /// A failed item can be removed (otherwise the upload bar never disappears), and its source file is deleted.
    func testRemoveFailedJobAndDiscardSources() async throws {
        let client = ZiplineClient(server: URL(string: "https://h")!, token: "T", transport: transport,
                                   clientInfo: ClientInfo(device: "iPhone", appVersion: "1.0.0"))
        let uploader = Uploader(client: client, chunks: .fallback, retry: RetryPolicy(maxRetries: 0, sleep: { _ in }),
                                tempDirectory: dir.appendingPathComponent("tmp"))
        var discarded: [String] = []
        let q = UploadQueue(uploader: uploader) { discarded.append($0.filename) }
        q.enqueue(try sources(2), options: UploadOptions())
        try await eventually("2 running") { transport.inFlight.count == 2 }
        transport.release("f1.txt")
        transport.release("f2.txt", .success(FixtureTransport.json(400, #"{"error":"Quota","code":5002,"statusCode":400}"#)))
        await q.waitUntilIdle()
        XCTAssertTrue(q.hasFinished)

        let failed = try XCTUnwrap(q.jobs.first { if case .failed = $0.state { true } else { false } })
        q.clearFinished()
        XCTAssertEqual(q.jobs.map(\.id), [failed.id], "the failed one stays for retry")
        XCTAssertFalse(q.hasFinished)
        XCTAssertEqual(discarded, ["f1.txt"])

        q.remove(failed.id)
        XCTAssertTrue(q.jobs.isEmpty)
        XCTAssertEqual(discarded, ["f1.txt", "f2.txt"])
    }

    /// remove doesn't take out a running item (cancel stops that).
    func testRemoveIgnoresActiveJob() async throws {
        let q = queue()
        q.enqueue(try sources(1), options: UploadOptions())
        try await eventually("running") { transport.inFlight.count == 1 }
        q.remove(q.jobs[0].id)
        XCTAssertEqual(q.jobs.count, 1)
        transport.release("f1.txt")
        await q.waitUntilIdle()
    }
}
