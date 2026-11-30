import SwiftUI
import ZiplineKit
import ZiplineUI

struct TOTPEnableSheet: View {
    @Environment(SessionManager.self) private var session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let secret: String
    let qrCodeDataURL: String
    let onEnabled: () async -> Void

    @State private var code = ""
    @State private var codeError: String?
    @State private var error: ZiplineError?
    @State private var isSaving = false
    @State private var toast: String?

    var body: some View {
        NavigationStack {
            Form {
                if let error {
                    ErrorBanner(error)
                }
                Section {
                    if let image = UIImage(dataURL: qrCodeDataURL) {
                        Image(uiImage: image)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 220)
                            .frame(maxWidth: .infinity)
                            .accessibilityLabel("QR code for the authenticator app")
                    }
                    LabeledContent {
                        Button("Copy", systemImage: "doc.on.doc", action: copySecret)
                            .labelStyle(.iconOnly)
                    } label: {
                        Text(secret)
                            .codeStyle()
                            .textSelection(.enabled)
                    }
                    Button("Add to Passwords App", action: openPasswords)
                }
                Section {
                    TextField("6-Digit Code", text: $code)
                        .textContentType(.oneTimeCode)
                        .keyboardType(.numberPad)
                        .monospaced()
                    if let codeError {
                        Text(codeError).fieldErrorStyle()
                    }
                }
            }
            .navigationTitle("Two-Factor Authentication")
            .errorFeedback(codeError)
            .motion(Motion.snappy, value: codeError)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Turn On") { Task { await enable() } }
                        .disabled(code.count != 6 || isSaving)
                }
            }
            .toast($toast)
        }
    }

    private func copySecret() {
        UIPasteboard.general.copySecret(secret)
        toast = "Copied"
    }

    private func openPasswords() {
        openURL(TOTPLink.url(username: session.credentials?.username ?? "", secret: secret))
    }

    private func enable() async {
        guard let client = session.client else { return }
        codeError = nil
        error = nil
        isSaving = true
        defer { isSaving = false }
        do {
            try await client.enableTOTP(secret: secret, code: code)
            await onEnabled()
            dismiss()
        } catch {
            if case .api(_, 1045, _) = error {
                codeError = "Incorrect code."
                code = ""
            } else {
                self.error = error.logged()
            }
        }
    }
}
