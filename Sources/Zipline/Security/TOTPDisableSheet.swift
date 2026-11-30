import SwiftUI
import ZiplineKit
import ZiplineUI

struct TOTPDisableSheet: View {
    @Environment(SessionManager.self) private var session
    @Environment(\.dismiss) private var dismiss
    let onDisabled: () async -> Void

    @State private var code = ""
    @State private var codeError: String?
    @State private var error: ZiplineError?
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            Form {
                if let error {
                    ErrorBanner(error)
                }
                Section {
                    TextField("6-Digit Code", text: $code)
                        .textContentType(.oneTimeCode)
                        .keyboardType(.numberPad)
                        .monospaced()
                    if let codeError {
                        Text(codeError).fieldErrorStyle()
                    }
                } footer: {
                    Text("Enter the current code to turn it off.")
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
                    Button("Turn Off") { Task { await disable() } }
                        .disabled(code.count != 6 || isSaving)
                }
            }
        }
    }

    private func disable() async {
        guard let client = session.client else { return }
        codeError = nil
        error = nil
        isSaving = true
        defer { isSaving = false }
        do {
            try await client.disableTOTP(code: code)
            await onDisabled()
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
