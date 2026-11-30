import SwiftPieces
import SwiftUI

/// Two-factor authentication: a 6-digit code, submitted automatically on the 6th digit.
struct TOTPStepView: View {
    let model: LoginFlowModel

    // The code lives only here and is cleared right after submitting.
    @State private var code = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        LoginStepLayout(title: "Two-Factor Authentication", subtitle: "Enter the 6-digit code from your authenticator app.") {
            // The field gives the error haptic itself when the code is wrong.
            FormField("Code", text: $code, error: model.errorMessage,
                      textContentType: .oneTimeCode, keyboardType: .numberPad, style: .login)
                .focused($isFocused)
            if model.isWorking {
                ProgressView()
                    .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { isFocused = true }
        .onChange(of: code) { submitIfComplete() }
        .motion(Motion.snappy, value: model.errorMessage)
        .motion(Motion.snappy, value: model.isWorking)
    }

    private func submitIfComplete() {
        let digits = code.filter(\.isNumber)
        if digits != code { code = digits }
        guard digits.count >= 6, !model.isWorking else { return }
        let entered = String(digits.prefix(6))
        Task {
            await model.login(totpCode: entered)
            // On error (1045) the field empties, focus stays.
            code = ""
            isFocused = true
        }
    }
}
