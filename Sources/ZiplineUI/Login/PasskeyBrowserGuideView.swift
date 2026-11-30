import SwiftUI

/// Sign-in through the browser: for passkeys (when native isn't available) and for Google.
struct PasskeyBrowserGuideView: View {
    let model: LoginFlowModel
    let google: Bool

    @Environment(\.openURL) private var openURL

    var body: some View {
        LoginStepLayout(title: google ? "Sign In with Google" : "Sign In with Passkey") {
            step(1, google ? "Sign in with your Google account in the browser." : "Sign in with your passkey in the browser.")
            Button("Open in Browser", action: openBrowser)
                .buttonStyle(.bordered)
            step(2, "Open the menu in the top right and choose “Copy token”.")
            step(3, "Come back here and tap Paste.")
            PasteButton(payloadType: String.self) { strings in
                guard let token = strings.first else { return }
                Task { await model.login(pastedToken: token) }
            }
            .disabled(model.isWorking)
            if model.isWorking {
                ProgressView()
            }
            if let message = model.errorMessage {
                Text(message)
                    .fieldErrorStyle()
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .errorFeedback(model.errorMessage)
        .motion(Motion.snappy, value: model.errorMessage)
        .motion(Motion.snappy, value: model.isWorking)
    }

    private func step(_ number: Int, _ text: String) -> some View {
        Text("\(number). \(text)")
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func openBrowser() {
        guard let server = model.server else { return }
        openURL(google ? OAuthProvider.google.startURL(server: server) : server.appending(path: "auth/login"))
    }
}
