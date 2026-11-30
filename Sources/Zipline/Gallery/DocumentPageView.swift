import SwiftUI
import ZiplineKit
import ZiplineUI

/// PDF and other files in the viewer: icon, name, size, and "Open" (download → QuickLook).
struct DocumentPageView: View {
    let file: ZiplineFile
    let isDownloading: Bool
    let open: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: file.kind == .pdf ? "doc.richtext" : "doc")
                .font(.system(.largeTitle))
                .imageScale(.large)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(file.name)
                .font(.headline)
                .multilineTextAlignment(.center)
            Text(Formatters.size(file.size))
                .font(.subheadline)
                .numericStyle()
                .foregroundStyle(.secondary)
            if isDownloading {
                ProgressView()
            } else {
                Button("Open", action: open)
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accentFill)
            }
        }
        .padding()
        .motion(Motion.snappy, value: isDownloading)
    }
}
