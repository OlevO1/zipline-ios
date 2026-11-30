import SwiftUI
import ZiplineKit
import ZiplineUI

/// Password-protected file in the viewer: even the owner must enter the password to see the content
/// (the server requires an access token on the `raw` endpoint, raw.ts).
struct PasswordPromptPage: View {
    let file: ZiplineFile
    /// nil on success, otherwise the error message.
    let unlock: (String) async -> String?

    // The password lives here only until unlocking.
    @State private var password = ""
    @State private var errorMessage: String?
    @State private var isWorking = false
    @State private var failures = 0

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.fill")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("Password Protected")
                .font(.headline)
            Text(file.name)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            SecureField("Password", text: $password)
                .textContentType(.password)
                .textFieldStyle(.roundedBorder)
                .submitLabel(.go)
                .onSubmit(submit)
                .frame(maxWidth: 320)
            if let errorMessage {
                Text(errorMessage)
                    .fieldErrorStyle()
            }
            if isWorking {
                ProgressView()
            } else {
                Button("Open", action: submit)
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accentFill)
                    .disabled(password.isEmpty)
            }
        }
        .padding()
        .motion(Motion.snappy, value: errorMessage)
        .motion(Motion.snappy, value: isWorking)
        .sensoryFeedback(.error, trigger: failures)
    }

    private func submit() {
        guard !password.isEmpty, !isWorking else { return }
        isWorking = true
        Task {
            errorMessage = await unlock(password)
            if errorMessage != nil { failures += 1 }
            password = ""
            isWorking = false
        }
    }
}
