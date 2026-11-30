import SwiftPieces
import SwiftUI

/// Full-width primary button of the sign-in steps: SwiftPieces' `CommitButton`, showing its progress ring while a request runs.
/// Disable it with `.disabled(_:)` as any other button.
struct LoginSubmitButton: View {
    let title: String
    let isWorking: Bool
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        // The phase follows the model; the button never needs to write it back.
        CommitButton(title, phase: .constant(isWorking ? .loading : isEnabled ? .idle : .disabled),
                     tint: Theme.accentFill, action: action)
    }
}

extension FormField.Style {
    /// The house field with the app's accent as focus ring.
    static let login = FormField.Style(focusRing: Theme.accent)
}
