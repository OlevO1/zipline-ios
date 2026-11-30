import Foundation
import Observation

/// One item of the queue.
public struct UploadJob: Identifiable, Sendable, Hashable {
    public enum State: Sendable, Hashable {
        case waiting, uploading(sent: Int64, total: Int64), done(UploadedFile), failed(ZiplineError), cancelled

        // ZiplineError is only Equatable, so the hash takes the error text; == is synthesized
        public func hash(into hasher: inout Hasher) {
            switch self {
            case .waiting: hasher.combine(0)
            case .uploading(let sent, let total): hasher.combine(1); hasher.combine(sent); hasher.combine(total)
            case .done(let file): hasher.combine(2); hasher.combine(file)
            case .failed(let error): hasher.combine(3); hasher.combine(String(describing: error))
            case .cancelled: hasher.combine(4)
            }
        }
    }

    public let id: UUID
    public let source: UploadSource
    public let options: UploadOptions
    public var state: State
}

/// Parallel upload queue (2 at a time by default). The `Uploader` actor does the uploading, the queue only tracks state.
@MainActor @Observable public final class UploadQueue {
    public private(set) var jobs: [UploadJob] = []

    @ObservationIgnored private let uploader: Uploader
    @ObservationIgnored private let maxConcurrent: Int
    @ObservationIgnored private var tasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var idleWaiters: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private let discard: (UploadSource) -> Void

    /// - Parameter discard: called with the source file of an item leaving the queue (the app deletes the prepared copy here).
    public init(uploader: Uploader, maxConcurrent: Int = 2, discard: @escaping (UploadSource) -> Void = { _ in }) {
        self.uploader = uploader
        self.maxConcurrent = max(1, maxConcurrent)
        self.discard = discard
    }

    /// There is a waiting or running item.
    public var isRunning: Bool {
        jobs.contains(where: Self.isActive)
    }

    /// Links of the finished items, in the order they were added.
    public var finishedLinks: [URL] {
        jobs.compactMap { if case .done(let file) = $0.state { file.url } else { nil } }
    }

    public func enqueue(_ sources: [UploadSource], options: UploadOptions) {
        jobs += sources.map { UploadJob(id: UUID(), source: $0, options: options, state: .waiting) }
        pump()
    }

    public func cancel(_ id: UploadJob.ID) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        switch jobs[index].state {
        case .waiting, .uploading:
            tasks.removeValue(forKey: id)?.cancel()
            jobs[index].state = .cancelled
            pump()
        default:
            return
        }
    }

    public func retry(_ id: UploadJob.ID) {
        guard let index = jobs.firstIndex(where: { $0.id == id }), case .failed = jobs[index].state else { return }
        jobs[index].state = .waiting
        pump()
    }

    /// There is an item that can be cleared (done or cancelled).
    public var hasFinished: Bool {
        jobs.contains(where: Self.isFinished)
    }

    /// Removes done and cancelled items; failed ones stay (they can be retried).
    public func clearFinished() {
        removeJobs(where: Self.isFinished)
    }

    /// Removes one item that isn't running (done, failed or cancelled).
    public func remove(_ id: UploadJob.ID) {
        removeJobs { $0.id == id && !Self.isActive($0) }
    }

    /// Returns when there is no waiting or running item (the share extension uses this to wait for the end).
    public func waitUntilIdle() async {
        guard isRunning else { return }
        await withCheckedContinuation { idleWaiters.append($0) }
    }

    // MARK: - Internal

    private static func isActive(_ job: UploadJob) -> Bool {
        switch job.state {
        case .waiting, .uploading: true
        default: false
        }
    }

    private static func isFinished(_ job: UploadJob) -> Bool {
        switch job.state {
        case .done, .cancelled: true
        default: false
        }
    }

    private func removeJobs(where shouldRemove: (UploadJob) -> Bool) {
        let removed = jobs.filter(shouldRemove)
        guard !removed.isEmpty else { return }
        jobs.removeAll(where: shouldRemove)
        removed.forEach { discard($0.source) }
    }

    private func pump() {
        while tasks.count < maxConcurrent, let index = jobs.firstIndex(where: { $0.state == .waiting }) {
            start(jobs[index])
        }
        if !isRunning {
            let waiters = idleWaiters
            idleWaiters = []
            waiters.forEach { $0.resume() }
        }
    }

    private func start(_ job: UploadJob) {
        let id = job.id
        update(id) { $0 = .uploading(sent: 0, total: job.source.size) }
        let uploader = uploader
        let throttle = ProgressThrottle(interval: .milliseconds(100))
        // the Task keeps the queue alive until it ends (finish() removes it from tasks, so no cycle remains)
        tasks[id] = Task {
            let state: UploadJob.State
            do throws(ZiplineError) {
                let file = try await uploader.upload(job.source, options: job.options) { sent, total in
                    guard throttle.shouldEmit(sent: sent, total: total) else { return }
                    Task { @MainActor in self.progress(id, sent: sent, total: total) }
                }
                state = .done(file)
            } catch .cancelled {
                state = .cancelled
            } catch {
                state = .failed(error)
            }
            self.finish(id, state)
        }
    }

    private func progress(_ id: UUID, sent: Int64, total: Int64) {
        update(id) { state in
            // a late (or reordered) update must not overwrite the finished state, and must not go backwards
            if case .uploading(let current, _) = state, sent > current { state = .uploading(sent: sent, total: total) }
        }
    }

    private func finish(_ id: UUID, _ state: UploadJob.State) {
        tasks[id] = nil
        update(id) { current in
            if case .uploading = current { current = state }   // cancel() has already set .cancelled
        }
        pump()
    }

    private func update(_ id: UUID, _ change: (inout UploadJob.State) -> Void) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        change(&jobs[index].state)
    }
}

/// Lets through at most one progress update per `interval`; 100% always passes.
final class ProgressThrottle: @unchecked Sendable {
    private let lock = NSLock()
    private let interval: Duration
    private var last: ContinuousClock.Instant?

    init(interval: Duration) {
        self.interval = interval
    }

    func shouldEmit(sent: Int64, total: Int64) -> Bool {
        let now = ContinuousClock.now
        return lock.withLock {
            guard sent >= total || last.map({ now - $0 >= interval }) ?? true else { return false }
            last = now
            return true
        }
    }
}
