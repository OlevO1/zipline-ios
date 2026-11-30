import SwiftUI
import ZiplineUI

/// A number on a compact card (Statistics).
struct StatCard: View {
    let title: String
    let value: String

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.title2.weight(.semibold))
                    .numericStyle()
            }
        }
        .accessibilityElement(children: .combine)
    }
}
