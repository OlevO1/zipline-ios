import AuthenticationServices
import SwiftPieces
import SwiftUI
import ZiplineKit
import ZiplinePlatform

/// Step 2: sign-in methods according to the server's settings. What's disabled on the server isn't shown.
struct CredentialsStepView: View {
    @Bindable var model: LoginFlowModel

    @Environment(\.authorizationController) private var authorizationController
    @State private var oauthProvider: OAuthProvider?
    @FocusState private var focus: Field?

    private enum Field { case username, password }

    var body: some View {
        LoginStepLayout(title: model.config?.website.title ?? model.host, subtitle: "Sign in to \(model.host)") {
            if model.allowsLocalLogin {
                FormField("Username", text: $model.username, leading: Image(systemName: "person"),
                          textContentType: .username, submitLabel: .next, onSubmit: { focus = .password },
                          style: .login)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .username)
                // The server answers a wrong username and a wrong password alike, so the error sits on the last field.
                SecureEntry("Password", text: $model.password, leading: Image(systemName: "lock"), error: model.errorMessage,
                            showsStrength: false, showsRequirements: false, submitLabel: .go, onSubmit: login)
                    .textContentType(.password)
                    .focused($focus, equals: .password)
                LoginSubmitButton(title: "Sign In", isWorking: model.isWorking, action: login)
                    .disabled(model.username.isEmpty || model.password.isEmpty)
                    .padding(.top, Theme.smallSpacing)
                divider
            } else if let message = model.errorMessage {
                Text(message)
                    .fieldErrorStyle()
            }
            alternatives
            footer
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        // The password field signals the error itself; only OAuth-only servers need a separate haptic.
        .errorFeedback(model.allowsLocalLogin ? nil : model.errorMessage)
        .motion(Motion.snappy, value: model.errorMessage)
        .sheet(item: $oauthProvider) { provider in
            OAuthSheet(model: model, provider: provider)
        }
    }

    private var divider: some View {
        HStack(spacing: 12) {
            VStack { Divider() }
            Text("or")
                .font(.footnote)
                .foregroundStyle(.secondary)
            VStack { Divider() }
        }
        .padding(.vertical, 4)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var alternatives: some View {
        VStack(spacing: Theme.smallSpacing) {
            if model.config?.mfa.passkeys == true {
                alternative("Sign In with Passkey", systemImage: "person.badge.key", action: passkey)
            }
            if let config = model.config {
                ForEach(OAuthProvider.allCases.filter { $0.isEnabled(in: config) }) { provider in
                    alternative(provider.buttonTitle, systemImage: "arrow.up.forward.app") { oauth(provider) }
                }
            }
            alternative("Sign In with API Token", systemImage: "key") { model.path.append(.token) }
            if model.config?.features.userRegistration == true {
                Button("Create Account") { model.path.append(.register) }
                    .padding(.top, Theme.smallSpacing)
            }
        }
        .disabled(model.isWorking)
    }

    private var footer: some View {
        HStack(spacing: 4) {
            Text("\(model.host) ·")
                .foregroundStyle(.secondary)
            Button("Change Server", action: model.changeServer)
        }
        .font(.footnote)
        .frame(maxWidth: .infinity)
        .padding(.top, Theme.smallSpacing)
    }

    private func alternative(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
    }

    private func login() {
        Task { await model.login() }
    }

    private func passkey() {
        if PasskeyAuthenticator.isAvailable {
            Task { await model.loginWithPasskey(using: authorizationController) }
        } else {
            model.path.append(.browserGuide(google: false))
        }
    }

    private func oauth(_ provider: OAuthProvider) {
        // Google forbids signing in from an embedded WebView (disallowed_useragent): browser + token.
        if provider == .google {
            model.path.append(.browserGuide(google: true))
        } else {
            oauthProvider = provider
        }
    }
}
