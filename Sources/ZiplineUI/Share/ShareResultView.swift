import SwiftUI
import ZiplineKit

/// Result of the share: links can be copied row by row, a failed item has "Retry" next to it.
struct ShareResultView: View {
    let shortLinks: [ShortLinkResult]
    let jobs: [UploadJob]
    /// This many links went to the clipboard (0 if `copyLinkWhenDone` was off).
    let copiedCount: Int
    let retryShortLink: (ShortLinkResult.ID) -> Void
    let retryJob: (UploadJob.ID) -> Void
    let finish: () -> Void

    var body: some View {
        NavigationStack {
            List {
                if !shortLinks.isEmpty {
                    Section {
                        ForEach(shortLinks) { result in
                            ShortLinkRow(result: result) { retryShortLink(result.id) }
                        }
                    }
                }
                if !jobs.isEmpty {
                    Section {
                        ForEach(jobs) { job in
                            UploadJobRow(job: job, retry: { retryJob(job.id) })
                        }
                    }
                }
                if copiedCount > 0 {
                    Section {
                        Label(Formatters.copiedLinks(copiedCount), systemImage: "doc.on.clipboard")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Done")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Button(action: finish) {
                    Text("Done")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accentFill)
                .controlSize(.large)
                .padding(Theme.spacing)
                .background(Theme.groupedBackground)
            }
        }
    }
}

private struct ShortLinkRow: View {
    let result: ShortLinkResult
    let retry: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                if let link = result.link {
                    Text(link.absoluteString)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Text(result.destination.absoluteString)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let errorMessage = result.errorMessage {
                    Text("Error: \(errorMessage)")
                        .fieldErrorStyle()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let link = result.link {
                CopyLinkButton(link)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
            } else if result.errorMessage != nil {
                Button("Retry", action: retry)
                    .buttonStyle(.bordered)
            }
        }
    }
}
