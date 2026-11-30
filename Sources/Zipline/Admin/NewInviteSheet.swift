import SwiftUI
import ZiplineKit
import ZiplineUI

struct NewInviteSheet: View {
    @Environment(SessionManager.self) private var session
    @Environment(\.dismiss) private var dismiss
    let onCreated: (Invite) async -> Void

    /// The server's `expiresAt` values (ms format) with their labels.
    private static let expiries = [("never", "Never"), ("1d", "1 Day"), ("7d", "7 Days"), ("30d", "30 Days")]

    @State private var expiresAt = "never"
    @State private var maxUses = ""
    @State private var error: ZiplineError?
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            Form {
                if let error {
                    ErrorBanner(error)
                }
                Picker("Expiration", selection: $expiresAt) {
                    ForEach(Self.expiries, id: \.0) { value, title in
                        Text(title).tag(value)
                    }
                }
                TextField("Max Uses", text: $maxUses)
                    .keyboardType(.numberPad)
            }
            .navigationTitle("New Invite")
            .sensoryFeedback(.selection, trigger: expiresAt)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { Task { await create() } }
                        .disabled(isSaving || !(maxUses.isEmpty || (Int(maxUses) ?? 0) >= 1))
                }
            }
        }
    }

    private func create() async {
        guard let client = session.client else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let invite = try await client.createInvite(expiresAt: expiresAt, maxUses: Int(maxUses))
            await onCreated(invite)
            dismiss()
        } catch {
            self.error = error.logged()
        }
    }
}
