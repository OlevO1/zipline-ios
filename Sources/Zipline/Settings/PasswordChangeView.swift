import SwiftUI
import ZiplineKit
import ZiplineUI

struct PasswordChangeView: View {
    @Environment(SessionManager.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var current = ""
    @State private var new = ""
    @State private var repeated = ""
    @State private var currentError: String?
    @State private var mismatch = false
    @State private var error: ZiplineError?
    @State private var isSaving = false

    var body: some View {
        Form {
            if let error {
                ErrorBanner(error)
            }
            Section {
                SecureField("Current Password", text: $current)
                    .textContentType(.password)
                if let currentError {
                    Text(currentError).fieldErrorStyle()
                }
            }
            Section {
                SecureField("New Password", text: $new)
                    .textContentType(.newPassword)
                SecureField("Repeat New Password", text: $repeated)
                    .textContentType(.newPassword)
                if mismatch {
                    Text("The passwords don’t match.").fieldErrorStyle()
                }
            }
            Section {
                Button("Save") { Task { await save() } }
                    .disabled(new.isEmpty || isSaving)
            }
        }
        .navigationTitle("Change Password")
        .errorFeedback(currentError)
        .sensoryFeedback(.error, trigger: mismatch) { _, new in new }
        .motion(Motion.snappy, value: currentError)
        .motion(Motion.snappy, value: mismatch)
    }

    private func save() async {
        currentError = nil
        error = nil
        mismatch = new != repeated
        guard !mismatch, let client = session.client else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            _ = try await client.updateMe(UserPatch(password: new, currentPassword: current))
            dismiss()
        } catch {
            if case .api(_, let code?, _) = error, code == 1066 || code == 1067 {
                currentError = error.userMessage
            } else {
                self.error = error.logged()
            }
        }
    }
}
