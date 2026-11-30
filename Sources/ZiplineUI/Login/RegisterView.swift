import SwiftPieces
import SwiftUI

/// Registration, with an optional invite code or link.
struct RegisterView: View {
    let model: LoginFlowModel

    @State private var username = ""
    @State private var password = ""
    @State private var passwordAgain = ""
    @State private var invite = ""
    @FocusState private var focus: Field?

    private enum Field { case username, password, passwordAgain, invite }

    private var passwordsDiffer: Bool {
        !passwordAgain.isEmpty && password != passwordAgain
    }

    private var canSubmit: Bool {
        !username.isEmpty && !password.isEmpty && password == passwordAgain
    }

    var body: some View {
        LoginStepLayout(title: "Create Account") {
            FormField("Username", text: $username, leading: Image(systemName: "person"),
                      textContentType: .username, submitLabel: .next, onSubmit: { focus = .password },
                      style: .login)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focus, equals: .username)
            SecureEntry("Password", text: $password, leading: Image(systemName: "lock"), showsStrength: false, showsRequirements: false,
                        submitLabel: .next, onSubmit: { focus = .passwordAgain })
                .textContentType(.newPassword)
                .focused($focus, equals: .password)
            SecureEntry("Confirm Password", text: $passwordAgain, leading: Image(systemName: "lock"),
                        error: passwordsDiffer ? "The passwords don’t match." : nil,
                        showsStrength: false, showsRequirements: false, submitLabel: .next, onSubmit: { focus = .invite })
                .textContentType(.newPassword)
                .focused($focus, equals: .passwordAgain)
            // The server's answer (taken name, bad invite) sits on the last field, as on the sign-in step.
            FormField("Invite Code or Link (Optional)", text: $invite, error: model.errorMessage,
                      submitLabel: .go, onSubmit: register, style: .login)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focus, equals: .invite)
            LoginSubmitButton(title: "Create Account", isWorking: model.isWorking, action: register)
                .disabled(!canSubmit)
                .padding(.top, Theme.smallSpacing)
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .motion(Motion.snappy, value: model.errorMessage)
    }

    private func register() {
        guard canSubmit, !model.isWorking else { return }
        Task {
            await model.register(username: username, password: password, invite: invite)
            // On success the view disappears; on error the fields stay so they can be fixed.
        }
    }
}
