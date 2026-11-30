import SwiftUI
import ZiplineKit

/// Solid error banner with an optional "Retry" button.
public struct ErrorBanner: View {
    private let message: String
    private let retry: (() -> Void)?
    @State private var errors = 0
    /// The last signalled message: reappearing (e.g. switching tabs while offline) doesn't signal again.
    @State private var signaled: String?

    public init(_ error: ZiplineError, retry: (() -> Void)? = nil) {
        self.init(message: error.userMessage, retry: retry)
    }

    /// For ready-made text (e.g. `SessionManager.signOutMessage`).
    public init(message: String, retry: (() -> Void)? = nil) {
        self.message = message
        self.retry = retry
    }

    public var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            Text(message)
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let retry {
                Button("Retry", action: retry)
                    .buttonStyle(.bordered)
            }
        }
        .padding(12)
        .background(Theme.cardBackground, in: .rect(cornerRadius: Theme.cardCornerRadius))
        .accessibilityElement(children: .combine)
        // Error haptic on appearance and on a new message, only once for the same one.
        .task(id: message) {
            guard signaled != message else { return }
            signaled = message
            errors += 1
        }
        .sensoryFeedback(.error, trigger: errors)
    }
}
