import SwiftUI
import ZiplineUI

/// The "About" row. 7 taps → Diagnostics.
struct AboutView: View {
    let onUnlock: () -> Void
    @State private var taps = 0

    var body: some View {
        Button(action: tap) {
            LabeledContent {
                Text(version).monospacedDigit()
            } label: {
                Label { Text("About") } icon: { Image(systemName: "info.circle").foregroundStyle(Theme.accent) }
            }
        }
        .tint(.primary)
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
