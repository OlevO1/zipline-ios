import SwiftUI
import ZiplineKit

/// Row of one upload: thumbnail, name, state.
struct UploadJobRow: View {
    let job: UploadJob
    let retry: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            LocalThumbnail(source: job.source, size: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text(job.source.filename)
                    .lineLimit(1)
                    .truncationMode(.middle)
                status
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .motion(Motion.smooth, value: phase)
    }

    /// The kind of state, for the fade (progress steps don't count).
    private var phase: Int {
        switch job.state {
        case .waiting: 0
        case .uploading: 1
        case .done: 2
        case .failed: 3
        case .cancelled: 4
        }
    }

    @ViewBuilder private var status: some View {
        switch job.state {
        case .waiting:
            Text("Waiting")
                .font(.footnote)
                .foregroundStyle(.secondary)
        case .uploading(let sent, let total):
            let fraction = total > 0 ? min(1, Double(sent) / Double(total)) : 0
            // Only this row animates on progress steps, the list doesn't.
            Group {
                ProgressView(value: fraction)
                Text("\(Int(fraction * 100))%")
                    .font(.footnote)
                    .numericStyle()
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText(value: fraction))
            }
            .motion(Motion.smooth, value: fraction)
        case .done:
            Text("Done")
                .font(.footnote)
                .foregroundStyle(.secondary)
        case .failed(let error):
            Text("Error: \(error.userMessage)")
                .fieldErrorStyle()
        case .cancelled:
            Text("Cancelled")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var trailing: some View {
        switch job.state {
        case .done(let file):
            CopyLinkButton(file.url)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
        case .failed:
            Button("Retry", action: retry)
                .buttonStyle(.bordered)
        default:
            EmptyView()
        }
    }
}
