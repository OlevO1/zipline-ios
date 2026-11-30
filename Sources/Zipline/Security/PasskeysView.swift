import AuthenticationServices
import SwiftUI
import ZiplineKit
import ZiplinePlatform
import ZiplineUI

struct PasskeysView: View {
    @Environment(SessionManager.self) private var session
    @Environment(\.openURL) private var openURL
    @Environment(\.authorizationController) private var authorizationController
    @State private var passkeys: [Passkey] = []
    @State private var error: ZiplineError?
    @State private var isLoading = true
    @State private var deleting: Passkey?
    @State private var showsName = false
    @State private var newName = ""

    var body: some View {
        List {
            if let error {
                ErrorBanner(error) { Task { await load() } }
            }
            Section {
                ForEach(passkeys) { passkey in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(passkey.name)
                        if let createdAt = passkey.createdAt {
                            Text("Created: \(Formatters.date(createdAt))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        if let lastUsed = passkey.lastUsed {
                            Text("Last used: \(Formatters.date(lastUsed))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions {
                        Button("Delete", systemImage: "trash") { deleting = passkey }
                            .tint(.red)
                    }
                }
            }
            Section {
                if PasskeyAuthenticator.isAvailable {
                    Button("Add Passkey") {
                        newName = UIDevice.current.name
                        showsName = true
                    }
                } else {
                    Button("Add Passkey on the Web", action: openWebSettings)
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if passkeys.isEmpty, error == nil, isLoading {
                ProgressView()
            }
        }
        .navigationTitle("Passkeys")
        .motion(Motion.smooth, value: passkeys.map(\.id))
        .motion(Motion.smooth, value: isLoading)
        .confirmationDialog("Delete Passkey?", item: $deleting, titleVisibility: .visible) { passkey in
            Button("Delete", role: .destructive) { Task { await delete(passkey) } }
        }
        .sensoryFeedback(.warning, trigger: deleting) { _, new in new != nil }
        .alert("Add Passkey", isPresented: $showsName) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Add") { Task { await add() } }
        }
        .refreshableWithHaptics { await load() }
        .task { await load() }
    }

    private func openWebSettings() {
        guard let server = session.credentials?.server else { return }
        openURL(server.appending(path: "dashboard/settings"))
    }

    private func load() async {
        guard let client = session.client else { return }
        do {
            passkeys = try await client.passkeys()
            error = nil
        } catch {
            // Interrupted by a tab switch: the list isn't empty, the next appearance reloads it.
            if Task.isCancelled { return }
            self.error = error.logged()
        }
        isLoading = false
    }

    private func add() async {
        guard let client = session.client else { return }
        do {
            let options = try PasskeyCreationOptions(json: try await client.passkeyRegistrationOptions())
            let registration = try await PasskeyAuthenticator.register(options, using: authorizationController)
            try await client.registerPasskey(name: newName, response: WebAuthn.registrationJSON(registration))
            await load()
        } catch {
            self.error = error.logged()
        }
    }

    private func delete(_ passkey: Passkey) async {
        guard let client = session.client else { return }
        do {
            try await client.deletePasskey(id: passkey.id)
            passkeys.removeAll { $0.id == passkey.id }
        } catch {
            self.error = error.logged()
        }
    }
}
