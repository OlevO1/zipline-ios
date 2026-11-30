import Foundation
import Observation
import os
import UIKit
import ZiplineKit
import ZiplinePlatform

/// The share process from confirmation to result.
/// No upload or shortening starts before `start()` is called.
@MainActor @Observable final class ShareFlowModel {
    enum Phase { case confirm, working, done }

    let payload: SharedPayload
    let client: ZiplineClient
    var plan: SharePlan
    var options: UploadOptions

    private(set) var phase = Phase.confirm
    private(set) var queue: UploadQueue?
    private(set) var shortLinks: [ShortLinkResult] = []
    private(set) var copiedCount = 0

    private var config: ServerPublicConfig?
    private var isCancelled = false
    /// The saved upload defaults: a short link gets only the password and limit set here by hand.
    private let defaults: UploadOptions

    init(payload: SharedPayload, client: ZiplineClient, config: ServerPublicConfig?) {
        self.payload = payload
        self.client = client
        self.config = config
        plan = Self.makePlan(payload, config)
        defaults = CredentialStore.shared.uploadDefaults()
        options = defaults
        clampExpiry()
    }

    /// The server settings may arrive after opening: the size limit and expiry adjust to them.
    func configChanged(_ config: ServerPublicConfig?) {
        guard phase == .confirm else { return }
        self.config = config
        let linkMode = plan.linkMode
        plan = Self.makePlan(payload, config)
        plan.linkMode = linkMode
        clampExpiry()
    }

    /// "Upload" / "Shorten".
    func start() async {
        guard phase == .confirm, plan.canProceed else { return }
        phase = .working
        Logger.ui.info("Share started: files \(self.plan.uploadable.count), texts \(self.payload.texts.count), links \(self.payload.webURLs.count) (shortening: \(self.plan.shortensLinks))")

        if plan.shortensLinks {
            shortLinks = payload.webURLs.map { ShortLinkResult(destination: $0) }
            for index in shortLinks.indices {
                await shorten(at: index)
            }
        }

        var sources = plan.uploadable
        // Text (and a link uploaded as text) goes up as a .txt file.
        let texts = payload.texts + (plan.shortensLinks ? [] : payload.webURLs.map(\.absoluteString))
        for text in texts {
            if let source = try? UploadStaging.stage(text: text) { sources.append(source) }
        }

        if !sources.isEmpty, !isCancelled {
            let uploader = Uploader(
                client: client,
                chunks: config.map(ChunkConfig.init) ?? .fallback,
                tempDirectory: UploadStaging.directory
            )
            let queue = UploadQueue(uploader: uploader, maxConcurrent: 2)
            self.queue = queue
            queue.enqueue(sources, options: options)
            await queue.waitUntilIdle()
        }
        finish()
    }

    func retry(job id: UploadJob.ID) async {
        guard let queue, phase == .done else { return }
        phase = .working
        queue.retry(id)
        await queue.waitUntilIdle()
        finish()
    }

    func retry(shortLink id: ShortLinkResult.ID) async {
        guard phase == .done, let index = shortLinks.firstIndex(where: { $0.id == id }) else { return }
        phase = .working
        await shorten(at: index)
        finish()
    }

    /// Cancel during upload: every running and queued item stops.
    func cancelAll() {
        Logger.ui.info("Share cancelled")
        isCancelled = true
        guard let queue else { return }
        for job in queue.jobs {
            queue.cancel(job.id)
        }
    }

    private func shorten(at index: Int) async {
        guard !isCancelled else { return }
        let request = ShortURLRequest(
            destination: shortLinks[index].destination,
            maxViews: options.maxViews == defaults.maxViews ? nil : options.maxViews,
            password: options.password == defaults.password ? nil : options.password,
            domain: options.domain
        )
        do throws(ZiplineError) {
            let short = try await client.createShortURL(request)
            shortLinks[index].link = client.publicURL(for: short, routes: nil)
            shortLinks[index].errorMessage = nil
        } catch {
            shortLinks[index].errorMessage = (error.logged() ?? error).userMessage
        }
    }

    private func finish() {
        guard !isCancelled else { return }
        let links = shortLinks.compactMap(\.link) + (queue?.finishedLinks ?? [])
        let failed = shortLinks.count(where: { $0.errorMessage != nil }) + (queue.map { UploadSummary(jobs: $0.jobs).failed } ?? 0)
        Logger.ui.info("Share finished: links \(links.count), errors \(failed)")
        if options.copyLinkWhenDone, !links.isEmpty {
            UIPasteboard.general.string = links.map(\.absoluteString).joined(separator: "\n")
            copiedCount = links.count
        } else {
            copiedCount = 0
        }
        phase = .done
    }

    private func clampExpiry() {
        options.expiry = options.expiry.clamped(maxExpiration: config?.files.maxExpiration)
    }

    private static func makePlan(_ payload: SharedPayload, _ config: ServerPublicConfig?) -> SharePlan {
        SharePlan(
            files: payload.files,
            linkCount: payload.webURLs.count,
            textCount: payload.texts.count,
            maxFileSize: config.flatMap { ByteSize.parse($0.files.maxFileSize) }
        )
    }
}
