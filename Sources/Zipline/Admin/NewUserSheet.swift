import SwiftUI
import ZiplineKit
import ZiplineUI

struct NewUserSheet: View {
    @Environment(SessionManager.self) private var session
    @Environment(\.dismiss) private var dismiss
    let onCreated: () async -> Void

    @State private var username = ""
    @State private var password = ""
    @State private var role = Role.user
    @State private var roleError: String?
    @State private var error: ZiplineError?
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            Form {
                if let error {
                    ErrorBanner(error)
                }
                Section {
                    TextField("Username", text: $username)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Password", text: $password)
                        .textContentType(.newPassword)
                }
                Section {
                    Picker("Role", selection: $role) {
                        ForEach(session.credentials?.role.assignableRoles ?? [.user], id: \.self) { role in
                            Text(role.title).tag(role)
                        }
                    }
                    if let roleError {
                        Text(roleError).fieldErrorStyle()
                    }
                }
            }
            .navigationTitle("New User")
            .sensoryFeedback(.selection, trigger: role)
            .errorFeedback(roleError)
            .motion(Motion.snappy, value: roleError)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { Task { await create() } }
                        .disabled(trimmedUsername.isEmpty || password.isEmpty || isSaving)
                }
            }
        }
    }

    private var trimmedUsername: String { username.trimmingCharacters(in: .whitespaces) }

    private func create() async {
        guard let client = session.client else { return }
        roleError = nil
        error = nil
        isSaving = true
        defer { isSaving = false }
        do {
            _ = try await client.createUser(username: trimmedUsername, password: password, role: role)
            await onCreated()
            dismiss()
        } catch {
            if case .api(_, let code?, _) = error, code == 3007 || code == 3008 {
                roleError = error.userMessage
            } else {
                self.error = error.logged()
            }
        }
    }
}
