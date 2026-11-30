import SwiftUI
import ZiplineKit
import ZiplineUI

/// Upload status above the tab bar (`.tabViewBottomAccessory`, the system provides the glass background).
struct UploadStatusAccessory: View {
    let queue: UploadQueue
    let action: () -> Void

    var body: some View {
        let summary = UploadSummary(jobs: queue.jobs)
        let icon = queue.isRunning ? "arrow.up.circle"
            : summary.failed > 0 ? "exclamationmark.triangle.fill"
            : summary.finished > 0 ? "checkmark.circle" : "arrow.up.circle"
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .accessibilityHidden(true)
                    .contentTransition(.symbolEffect(.replace))
                Text(summary.title)
                    .font(.subheadline)
                    .monospacedDigit()
                    .lineLimit(1)
                    .contentTransition(.numericText())
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .motion(Motion.snappy, value: summary.title)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the list of uploads")
    }
}
