import Foundation
import Observation
import UIKit
import ZiplineKit
import ZiplinePlatform

/// Shared services of the signed-in session: the upload queue and the public link routes.
/// Lives in the environment (`.environment(services)`), the tabs read it from there.
@MainActor @Observable final class AppServices {
    let queue: UploadQueue
    /// `/api/server/settings/web`: the file and link route (e.g. "/i", "/go"). nil until loaded.
    var webSettings: WebSettings?
    /// Increases after every finished upload round; the gallery refreshes on it.
    private(set) var finishedUploadRounds = 0

    /// The finished uploads whose link has already been put on the clipboard.
    @ObservationIgnored private var announced: Set<UploadJob.ID> = []
    @ObservationIgnored private let uploader: Uploader
    @ObservationIgnored private var backgroundTask = UIBackgroundTaskIdentifier.invalid

    init(client: ZiplineClient, serverConfig: ServerPublicConfig?) {
        uploader = Uploader(client: client, chunks: serverConfig.map(ChunkConfig.init) ?? .fallback,
                            tempDirectory: UploadStaging.directory)
        // The temp copy of an item leaving the queue (finished, cancelled, removed) is deleted immediately.
        queue = UploadQueue(uploader: uploader, discard: UploadStaging.remove)
    }

    /// Token exchange (new client) or late-arriving server config: the queue and running items stay,
    /// subsequent requests use the new client and chunking.
    func configure(client: ZiplineClient, serverConfig: ServerPublicConfig?) {
        let uploader = uploader
        let chunks = serverConfig.map(ChunkConfig.init) ?? .fallback
        Task { await uploader.configure(client: client, chunks: chunks) }
    }

    /// During an upload the app gets extra time even when backgrounded (as much as the system grants).
    func keepAlive(_ isRunning: Bool) {
        if isRunning, backgroundTask == .invalid {
            backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Uploads") { [weak self] in
                self?.endBackgroundTask()
            }
        } else if !isRunning {
            endBackgroundTask()
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    /// To be called when the queue empties. Returns the just-finished links meant for the clipboard
    /// (only those where `copyLinkWhenDone` was enabled).
    func collectFinishedLinks() -> [URL] {
        finishedUploadRounds += 1
        var links: [URL] = []
        for job in queue.jobs {
            guard case .done(let file) = job.state, !announced.contains(job.id) else { continue }
            announced.insert(job.id)
            if job.options.copyLinkWhenDone { links.append(file.url) }
        }
        return links
    }
}
