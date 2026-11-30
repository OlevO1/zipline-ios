import SwiftUI
import ZiplineKit
import ZiplineUI

/// Form shared by "New Link" and editing (`existing == nil` → new).
struct ShortURLEditor: View {
    @Environment(SessionManager.self) private var session
    @Environment(\.dismiss) private var dismiss
    private let existing: ShortURL?
    private let onSaved: (ShortURL) async -> Void
    private let onDeleted: () async -> Void

    @State private var destination: String
    @State private var vanity: String
    @State private var maxViews: String
    @State private var password = ""
    @State private var removesPassword = false
    @State private var enabled: Bool
    @State private var domain: String?
    @State private var destinationError: String?
    @State private var maxViewsError: String?
    @State private var vanityError: String?
    @State private var passwordError: String?
    @State private var error: ZiplineError?
    @State private var isSaving = false
    @State private var confirmsDelete = false

    init(existing: ShortURL?, onSaved: @escaping (ShortURL) async -> Void, onDeleted: @escaping () async -> Void) {
        self.existing = existing
        self.onSaved = onSaved
        self.onDeleted = onDeleted
        _destination = State(initialValue: existing?.destination ?? "")
        _vanity = State(initialValue: existing?.vanity ?? "")
        _maxViews = State(initialValue: existing?.maxViews.map(String.init) ?? "")
        _enabled = State(initialValue: existing?.enabled ?? true)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let error {
                    ErrorBanner(error)
                }
                Section {
                    TextField("Destination URL", text: $destination)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if existing == nil {
                        PasteButton(payloadType: URL.self) { urls in
                            if let url = urls.first { destination = url.absoluteString }
                        }
                    }
                    if let destinationError {
                        Text(destinationError).fieldErrorStyle()
                    }
                }
                Section {
                    TextField("Short Name (Optional)", text: $vanity)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if let vanityError {
                        Text(vanityError).fieldErrorStyle()
                    }
                }
                Section {
                    TextField("Max Views", text: $maxViews)
                        .keyboardType(.numberPad)
                    if let maxViewsError {
                        Text(maxViewsError).fieldErrorStyle()
                    }
                    SecureField("Password", text: $password)
                        .textContentType(.newPassword)
                        .disabled(removesPassword)
                    if let passwordError {
                        Text(passwordError).fieldErrorStyle()
                    }
                    if existing != nil {
                        Toggle("Remove Password", isOn: $removesPassword)
                    }
                    Toggle("Enabled", isOn: $enabled)
                    if existing == nil, domains.count > 1 {
                        Picker("Domain", selection: $domain) {
                            Text("Server Default").tag(String?.none)
                            ForEach(domains, id: \.self) { Text($0).tag(String?.some($0)) }
                        }
                    }
                }
                if existing != nil {
                    Section {
                        Button("Delete", role: .destructive) { confirmsDelete = true }
                            .confirmationDialog("Delete this link?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                                Button("Delete", role: .destructive) { Task { await delete() } }
                            }
                            .sensoryFeedback(.warning, trigger: confirmsDelete) { _, new in new }
                    }
                }
            }
            .navigationTitle(existing == nil ? "New Link" : "Edit Link")
            .errorFeedback(destinationError ?? maxViewsError ?? vanityError ?? passwordError)
            .motion(Motion.snappy, value: destinationError ?? maxViewsError ?? vanityError ?? passwordError)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(existing == nil ? "Shorten" : "Save") { Task { await save() } }
                        .disabled(isSaving)
                }
            }
        }
    }

    private var domains: [String] { session.serverConfig?.domains ?? [] }

    /// Only http(s) with a host; https if there is no scheme ("example.com").
    private var validDestination: URL? {
        var text = destination.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty, !text.contains("://") { text = "https://" + text }
        guard let url = URL(string: text),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              url.host() != nil else { return nil }
        return url
    }

    private func save() async {
        destinationError = nil
        maxViewsError = nil
        vanityError = nil
        passwordError = nil
        error = nil
        guard let url = validDestination else {
            destinationError = "Enter a valid http(s) link."
            return
        }
        let maxText = maxViews.trimmingCharacters(in: .whitespaces)
        let max = Int(maxText)
        guard maxText.isEmpty || (max ?? 0) >= 1 else {
            maxViewsError = "Enter at least 1, or leave it empty."
            return
        }
        // for a new link the password goes in a header (latin1); editing sends it in JSON
        guard existing != nil || UploadOptions.isValidPassword(password) else {
            passwordError = UploadOptionsForm.passwordError
            return
        }
        let name = vanity.trimmingCharacters(in: .whitespaces)
        guard let client = session.client else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let saved: ShortURL
            if let existing {
                saved = try await client.updateShortURL(id: existing.id, ShortURLPatch(
                    destination: url.absoluteString,
                    vanity: name.isEmpty ? .clear : .set(name),
                    maxViews: max.map { .set($0) } ?? .clear,
                    password: removesPassword ? .clear : (password.isEmpty ? nil : .set(password)),
                    enabled: enabled))
            } else {
                saved = try await client.createShortURL(ShortURLRequest(
                    destination: url,
                    vanity: name.isEmpty ? nil : name,
                    maxViews: max,
                    password: password.isEmpty ? nil : password,
                    enabled: enabled,
                    domain: domain))
            }
            await onSaved(saved)
            dismiss()
        } catch {
            if case .api(_, let code?, _) = error, code == 1041 || code == 1042 {
                vanityError = error.userMessage
            } else {
                self.error = error.logged()
            }
        }
    }

    private func delete() async {
        guard let client = session.client, let existing else { return }
        do {
            try await client.deleteShortURL(id: existing.id)
            await onDeleted()
            dismiss()
        } catch {
            self.error = error.logged()
        }
    }
}
