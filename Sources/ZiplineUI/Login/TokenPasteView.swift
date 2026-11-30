import SwiftPieces
import SwiftUI

/// Sign-in with an API token.
struct TokenPasteView: View {
    let model: LoginFlowModel

    // The token lives here only until sign-in; on success the view disappears and it goes into the Keychain.
    @State private var token = ""

    var body: some View {
        LoginStepLayout(title: "API Token", subtitle: "Sign in with your Zipline API token.") {
            HStack(spacing: Theme.smallSpacing) {
                SecureEntry("API Token", text: $token, leading: Image(systemName: "key"), error: model.errorMessage, showsStrength: false,
                            showsRequirements: false, submitLabel: .go, onSubmit: login)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                PasteButton(payloadType: String.self) { strings in
                    token = strings.first ?? ""
                }
                .labelStyle(.iconOnly)
            }
            LoginSubmitButton(title: "Sign In", isWorking: model.isWorking, action: login)
                .disabled(token.isEmpty)
                .padding(.top, Theme.smallSpacing)
            Text("You can find the token in the Zipline web dashboard: open the menu in the top right and choose “Copy token”.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .motion(Motion.snappy, value: model.errorMessage)
    }

    private func login() {
        guard !token.isEmpty, !model.isWorking else { return }
        Task { await model.login(pastedToken: token) }
    }
}
