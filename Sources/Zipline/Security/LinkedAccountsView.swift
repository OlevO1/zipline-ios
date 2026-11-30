import SwiftUI
import ZiplineKit
import ZiplineUI

struct LinkedAccountsView: View {
    @Environment(SessionManager.self) private var session
    @State private var accounts: [LinkedOAuth] = []
    @State private var swipeCommits = 0
    @State private var error: ZiplineError?
    @State private var isLoading = true
    /// An OAuth-only account could lock itself out by unlinking: ask for confirmation.
    @State private var unlinking: LinkedOAuth?

    var body: some View {
        List {
            if let error {
                ErrorBanner(error) { Task { await load() } }
            }
            Section {
                ForEach(accounts, id: \.provider) { account in
                    LabeledContent(account.provider.capitalized, value: account.username ?? "")
                        .swipeActions {
                            Button("Unlink", systemImage: "link.badge.minus") {
                                unlinking = account
                            }
                            .tint(.red)
                        }
                }
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("You can link a new account on the web.")
                    if let server = session.credentials?.server {
                        Link("Open in Browser", destination: server.appending(path: "dashboard/settings"))
                            .font(.footnote)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if accounts.isEmpty, error == nil, isLoading {
                ProgressView()
            }
        }
        .navigationTitle("Linked Accounts")
        .motion(Motion.smooth, value: accounts.map(\.provider))
        .motion(Motion.smooth, value: isLoading)
        .confirmationDialog("Unlink \(unlinking?.provider.capitalized ?? "")?", isPresented: $unlinking.isPresent(),
                            titleVisibility: .visible, presenting: unlinking) { account in
            Button("Unlink", role: .destructive) { Task { await unlink(account) } }
        }
        .sensoryFeedback(.warning, trigger: unlinking?.provider) { _, new in new != nil }
        .sensoryFeedback(.commit, trigger: swipeCommits)
        .refreshableWithHaptics { await load() }
        .task { await load() }
    }

    private func load() async {
        guard let client = session.client else { return }
        do {
            accounts = try await client.linkedOAuth()
            error = nil
        } catch {
            self.error = error.logged()
        }
        isLoading = false
    }

    private func unlink(_ account: LinkedOAuth) async {
        swipeCommits += 1
        guard let client = session.client else { return }
        do {
            try await client.unlinkOAuth(provider: account.provider)
            await load()
        } catch {
            self.error = error.logged()
        }
    }
}
