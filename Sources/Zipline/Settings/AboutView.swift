import SwiftUI
import ZiplineUI

/// The "About" row. 7 taps on the label → Diagnostics; the version opens the GitHub repository.
struct AboutView: View {
    let onUnlock: () -> Void
    @State private var taps = 0

    static let repository = URL(string: "https://github.com/OlevO1/zipline-ios")!

    var body: some View {
        // Borderless, so the label and the version are separate tap targets in the list row.
        HStack {
            Button(action: tap) {
                Label { Text("About") } icon: { Image(systemName: "info.circle").foregroundStyle(Theme.accent) }
            }
            .buttonStyle(.borderless)
            .tint(.primary)
            Spacer()
            Link(destination: Self.repository) {
                HStack(spacing: 4) {
                    Text(version).monospacedDigit()
                    Image(systemName: "arrow.up.right")
                        .font(.footnote.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Theme.accent)
            }
            .buttonStyle(.borderless)
            .accessibilityHint("Opens the GitHub repository")
        }
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "Zipline iOS \(short) (\(build))"
    }

    private func tap() {
        taps += 1
        if taps == 7 {
            taps = 0
            onUnlock()
        }
    }
}
