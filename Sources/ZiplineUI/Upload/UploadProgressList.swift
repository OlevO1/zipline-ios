import SwiftUI
import UIKit
import ZiplineKit

/// List of the upload queue. In a `NavigationStack` it puts the "Copy All" and
/// "Clear Finished" buttons in the bottom bar (the share extension has neither).
public struct UploadProgressList: View {
    private let queue: UploadQueue
    private let showsActions: Bool

    @Environment(ToastCenter.self) private var toasts: ToastCenter?
    @State private var cancels = 0

    public init(queue: UploadQueue, showsActions: Bool = true) {
        self.queue = queue
        self.showsActions = showsActions
    }

    public var body: some View {
        List(queue.jobs) { job in
            UploadJobRow(job: job, retry: { queue.retry(job.id) })
                .swipeActions {
                    if isActive(job) {
                        Button("Cancel", systemImage: "xmark", role: .destructive) {
                            cancels += 1
                            queue.cancel(job.id)
                        }
                    } else {
                        Button("Remove", systemImage: "trash", role: .destructive) {
                            queue.remove(job.id)
                        }
                    }
                }
        }
        .toolbar {
            if showsActions {
                ToolbarItemGroup(placement: .bottomBar) {
                    Button("Copy All", action: copyAll)
                        .disabled(queue.finishedLinks.isEmpty)
                    Spacer()
                    Button("Clear Finished", action: queue.clearFinished)
                        .disabled(!queue.hasFinished)
                }
            }
        }
        .motion(Motion.smooth, value: queue.jobs.map(\.id))
        .sensoryFeedback(.commit, trigger: cancels)
    }

    private func isActive(_ job: UploadJob) -> Bool {
        switch job.state {
        case .waiting, .uploading: true
        default: false
        }
    }

    private func copyAll() {
        let links = queue.finishedLinks
        UIPasteboard.general.string = links.map(\.absoluteString).joined(separator: "\n")
        toasts?.show(Formatters.copiedLinks(links.count))
    }
}
