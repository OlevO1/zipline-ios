import SwiftUI

/// Text styles. All built on Dynamic Type styles, no fixed font sizes.
public extension View {
    /// Token, TOTP secret, file ID.
    func codeStyle() -> some View {
        font(.footnote).monospaced()
    }

    /// Sizes and counts: digits are equal width, so they don't jump around in lists.
    func numericStyle() -> some View {
        monospacedDigit()
    }

    /// Error text under a field.
    func fieldErrorStyle() -> some View {
        font(.footnote).foregroundStyle(.red)
    }
}
