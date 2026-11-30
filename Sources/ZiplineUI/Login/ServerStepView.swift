import SwiftPieces
import SwiftUI
import ZiplineKit

/// Step 1: the server address.
struct ServerStepView: View {
    @Bindable var model: LoginFlowModel

    @Environment(\.openURL) private var openURL

    var body: some View {
        LoginStepLayout(title: "Zipline", subtitle: "Connect to your server to get started.", showsAppMark: true) {
            if let message = model.session.signOutMessage {
                ErrorBanner(message: message)
            }
            FormField("Server Address", text: $model.serverInput, prompt: "zipline.example.com",
                      leading: Image(systemName: "server.rack"), error: model.errorMessage,
                      textContentType: .URL, keyboardType: .URL, submitLabel: .continue, onSubmit: submit,
                      style: .login)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if model.needsSetup, let setupURL = model.setupURL {
                Button("Open in Browser") { openURL(setupURL) }
                    .buttonStyle(.bordered)
            }
            LoginSubmitButton(title: "Continue", isWorking: model.isWorking, action: submit)
                .disabled(model.serverInput.trimmingCharacters(in: .whitespaces).isEmpty)
                .padding(.top, Theme.smallSpacing)
        }
        .toolbar(.hidden, for: .navigationBar)
        .motion(Motion.snappy, value: model.needsSetup)
    }

    private func submit() {
        Task { await model.submitServer() }
    }
}
