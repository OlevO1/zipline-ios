import SwiftUI
import ZiplinePlatform

/// OAuth sign-in in an embedded web view (Discord, GitHub, OIDC).
/// `WebLoginView` captures the session cookie, which the model exchanges for a token.
struct OAuthSheet: View {
    let model: LoginFlowModel
    let provider: OAuthProvider

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                if let server = model.server {
                    WebLoginView(
                        startURL: provider.startURL(server: server),
                        server: server,
                        onSessionCookie: finish,
                        onError: fail
                    )
                    .opacity(model.isWorking ? 0 : 1)
                }
                if model.isWorking {
                    ProgressView()
                }
            }
            .navigationTitle(provider.buttonTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: dismiss.callAsFunction)
                }
            }
        }
    }

    private func finish(_ cookie: String) {
        Task {
            await model.login(sessionCookie: cookie)
            // On error the sheet closes and the error shows on the sign-in screen.
            dismiss()
        }
    }

    private func fail(_ message: String) {
        model.fail(message: message)
        dismiss()
    }
}
