import SwiftUI
import ZiplineKit
import ZiplineUI

struct UserDetailView: View {
    @Environment(SessionManager.self) private var session
    @Environment(\.dismiss) private var dismiss
    private let user: User

    @State private var role: Role
    @State private var newPassword = ""
    @State private var quotaKind: QuotaKind
    @State private var maxBytes: String
    @State private var maxFiles: String
    @State private var maxURLs: String
    @State private var deletesFiles = false
    @State private var showsDelete = false
    @State private var roleError: String?
    @State private var quotaError: String?
    @State private var error: ZiplineError?
    @State private var isSaving = false
    @State private var toast: String?

    init(user: User) {
        self.user = user
        _role = State(initialValue: user.role)
        let quota = user.quota
        let kind: QuotaKind = if quota?.filesQuota == QuotaKind.files.rawValue {
            .files
        } else if quota?.maxBytes != nil {
            .bytes
        } else {
            .none
        }
        _quotaKind = State(initialValue: kind)
        _maxBytes = State(initialValue: quota?.maxBytes ?? "")
        _maxFiles = State(initialValue: quota?.maxFiles.map(String.init) ?? "")
        _maxURLs = State(initialValue: quota?.maxUrls.map(String.init) ?? "")
    }

    var body: some View {
        Form {
            if let error {
                ErrorBanner(error)
            }
            Section {
                Picker("Role", selection: $role) {
                    ForEach(roles, id: \.self) { role in
                        Text(role.title).tag(role)
                    }
                }
                if let roleError {
                    Text(roleError).fieldErrorStyle()
                }
            }
            Section {
                SecureField("New Password", text: $newPassword)
                    .textContentType(.newPassword)
            }
            Section("Quota") {
                Picker("Files", selection: $quotaKind) {
                    ForEach(QuotaKind.allCases, id: \.self) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                switch quotaKind {
                case .bytes:
                    TextField("Max Size (e.g. 10gb)", text: $maxBytes)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                case .files:
                    TextField("Max Files", text: $maxFiles)
                        .keyboardType(.numberPad)
                case .none:
                    EmptyView()
                }
                TextField("Max Links", text: $maxURLs)
                    .keyboardType(.numberPad)
                if let quotaError {
                    Text(quotaError).fieldErrorStyle()
                }
            }
            // The server also forbids deleting your own account (3010); we don't even offer it here.
            if user.id != session.credentials?.userID {
                Section {
                    Toggle("Also Delete Files", isOn: $deletesFiles)
                    Button("Delete", role: .destructive) { showsDelete = true }
                        .confirmationDialog("Delete “\(user.username)”?", isPresented: $showsDelete,
                                            titleVisibility: .visible) {
                            Button("Delete", role: .destructive) { Task { await delete() } }
                        }
                        .sensoryFeedback(.warning, trigger: showsDelete) { _, new in new }
                }
            }
        }
        .disabled(isSaving)
        .navigationTitle(user.username)
        .sensoryFeedback(.selection, trigger: role)
        .sensoryFeedback(.selection, trigger: quotaKind)
        .errorFeedback(roleError ?? quotaError)
        .motion(Motion.snappy, value: quotaKind)
        .motion(Motion.snappy, value: roleError ?? quotaError)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { Task { await save() } }
            }
        }
        .toast($toast)
    }

    /// The assignable roles; the current one is shown even if it can no longer be assigned.
    private var roles: [Role] {
        let assignable = session.credentials?.role.assignableRoles ?? []
        return assignable.contains(user.role) ? assignable : [user.role] + assignable
    }

    /// The server's schema: `{filesType, maxBytes?, maxFiles?, maxUrls?}`; `null` removes the limit.
    private var quotaJSON: JSONValue? {
        var quota: [String: JSONValue] = ["filesType": .string(quotaKind.rawValue)]
        switch quotaKind {
        case .bytes:
            let bytes = maxBytes.trimmingCharacters(in: .whitespaces)
            guard ByteSize.parse(bytes) != nil else { return nil }
            quota["maxBytes"] = .string(bytes)
        case .files:
            guard let files = Int(maxFiles), files >= 1 else { return nil }
            quota["maxFiles"] = .number(Double(files))
        case .none:
            break
        }
        if maxURLs.isEmpty {
            quota["maxUrls"] = .null
        } else {
            guard let urls = Int(maxURLs), urls >= 1 else { return nil }
            quota["maxUrls"] = .number(Double(urls))
        }
        return .object(quota)
    }

    private func save() async {
        roleError = nil
        quotaError = nil
        error = nil
        guard let quota = quotaJSON else {
            quotaError = "Invalid quota."
            return
        }
        guard let client = session.client else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            _ = try await client.updateUser(id: user.id, AdminUserPatch(
                password: newPassword.isEmpty ? nil : newPassword,
                role: role == user.role ? nil : role,
                quota: quota))
            newPassword = ""
            toast = "Saved"
        } catch {
            if case .api(_, let code?, _) = error, code == 3007 || code == 3008 {
                roleError = error.userMessage
            } else {
                self.error = error.logged()
            }
        }
    }

    private func delete() async {
        guard let client = session.client else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await client.deleteUser(id: user.id, deleteFiles: deletesFiles)
            dismiss()
        } catch {
            self.error = error.logged()
        }
    }
}
