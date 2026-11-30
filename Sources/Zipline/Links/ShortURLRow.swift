import SwiftUI
import ZiplineKit

struct ShortURLRow: View {
    let url: ShortURL

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(url.vanity ?? url.code)
                    .font(.headline)
                if url.enabled == false {
                    Text("Off")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Text(url.destination)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(viewsText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private var viewsText: String {
        if let maxViews = url.maxViews {
            "\(url.views ?? 0)/\(maxViews)"
        } else {
            (url.views ?? 0).counted("view")
        }
    }
}
