import SwiftUI
import ZiplineKit
import ZiplineUI

struct SessionsView: View {
    @Environment(SessionManager.self) private var session
    @State private var sessions: [LoginSession] = []
    @State private var swipeCommits = 0
    @State private var error: ZiplineError?
    @State private var isLoading = true
    @State private var showsRevokeOthers = false

    var body: some View {
        List {
            if let error {
                ErrorBanner(error) { Task { await load() } }
            }
            Section {
                ForEach(sessions) { login in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(login.client ?? login.ua ?? "Unknown client")
                            if let device = login.device {
                                Text(device)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            if let createdAt = login.createdAt {
                                Text(Formatters.date(createdAt))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if login.current == true {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.tint)
                                .accessibilityLabel("Current session")
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .swipeActions {
                        if login.current != true {
                            Button("Sign Out", systemImage: "rectangle.portrait.and.arrow.right") {
                                Task { await revoke(login) }
                            }
                            .tint(.red)
                        }
                    }
                }
            }
            Section {
                Button("Sign Out All Other Sessions", role: .destructive) {
                    showsRevokeOthers = true
                }
                .disabled(sessions.count < 2)
                .confirmationDialog("Sign Out All Other Sessions?", isPresented: $showsRevokeOthers,
                                    titleVisibility: .visible) {
                    Button("Sign Out", role: .destructive) { Task { await revokeOthers() } }
                }
                .sensoryFeedback(.warning, trigger: showsRevokeOthers) { _, new in new }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if sessions.isEmpty, error == nil, isLoading {
                ProgressView()
            }
        }
        .navigationTitle("Sessions")
        .motion(Motion.smooth, value: sessions.map(\.id))
        .motion(Motion.smooth, value: isLoading)
        .sensoryFeedback(.commit, trigger: swipeCommits)
        .refreshableWithHaptics { await load() }
        .task { await load() }
    }

    private func load() async {
        guard let client = session.client else { return }
        do {
            sessions = try await client.sessions()
            error = nil
        } catch {
            // Interrupted by a tab switch: the list isn't empty, the next appearance reloads it.
            if Task.isCancelled { return }
            self.error = error.logged()
        }
        isLoading = false
    }

    private func revoke(_ login: LoginSession) async {
        swipeCommits += 1
        guard let client = session.client else { return }
        do {
            try await client.revokeSession(id: login.id)
            sessions.removeAll { $0.id == login.id }
        } catch {
            self.error = error.logged()
        }
    }

    private func revokeOthers() async {
        guard let client = session.client else { return }
        do {
            try await client.revokeOtherSessions()
            await load()
        } catch {
            self.error = error.logged()
        }
    }
}
