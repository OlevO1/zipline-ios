import SwiftUI
import ZiplineKit
import ZiplineUI

struct InvitesView: View {
    @Environment(SessionManager.self) private var session
    @State private var invites: [Invite] = []
    @State private var swipeCommits = 0
    @State private var error: ZiplineError?
    @State private var isLoading = true
    @State private var showsNew = false
    @State private var toast: String?

    var body: some View {
        List {
            if let error {
                ErrorBanner(error) { Task { await load() } }
            }
            ForEach(invites) { invite in
                VStack(alignment: .leading, spacing: 2) {
                    Text(invite.code).monospaced()
                    Text(invite.maxUses.map { "\(invite.uses)/\($0.counted("use"))" } ?? invite.uses.counted("use"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .numericStyle()
                    Text("Expiration: \(invite.expiresAt.map { Formatters.date($0) } ?? "Never")")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        Task { await delete(invite) }
                    }
                    Button("Copy", systemImage: "doc.on.doc") { copy(invite) }
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if invites.isEmpty, error == nil {
                if isLoading {
                    ProgressView()
                } else {
                    EmptyStateView("No Invites", systemImage: "envelope")
                }
            }
        }
        .navigationTitle("Invites")
        .motion(Motion.smooth, value: invites.map(\.id))
        .motion(Motion.smooth, value: isLoading)
        .sensoryFeedback(.commit, trigger: swipeCommits)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New Invite", systemImage: "plus") { showsNew = true }
            }
        }
        .sheet(isPresented: $showsNew) {
            NewInviteSheet { invite in
                copy(invite)
                await load()
            }
        }
        .refreshableWithHaptics { await load() }
        .task { await load() }
        .toast($toast)
    }

    private func load() async {
        guard let client = session.client else { return }
        do {
            invites = try await client.invites()
            error = nil
        } catch {
            // Interrupted by a tab switch: the list isn't empty, the next appearance reloads it.
            if Task.isCancelled { return }
            self.error = error.logged()
        }
        isLoading = false
    }

    private func copy(_ invite: Invite) {
        guard let client = session.client else { return }
        UIPasteboard.general.url = client.inviteURL(code: invite.code)
        toast = "Invite link copied"
    }

    private func delete(_ invite: Invite) async {
        swipeCommits += 1
        guard let client = session.client else { return }
        do {
            try await client.deleteInvite(id: invite.id)
            invites.removeAll { $0.id == invite.id }
        } catch {
            self.error = error.logged()
        }
    }
}
