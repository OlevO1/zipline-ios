import SwiftUI
import ZiplineKit
import ZiplineUI

struct UsersView: View {
    @Environment(SessionManager.self) private var session
    @State private var users: [User] = []
    @State private var searchText = ""
    @State private var error: ZiplineError?
    @State private var isLoading = true
    @State private var showsNew = false

    var body: some View {
        List {
            if let error {
                ErrorBanner(error) { Task { await load() } }
            }
            ForEach(filtered) { user in
                NavigationLink(value: SettingsRoute.user(user)) {
                    HStack(spacing: 12) {
                        AvatarView(dataURL: user.avatar, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(user.username)
                            Text(user.role.title)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if filtered.isEmpty, error == nil {
                if isLoading {
                    ProgressView()
                } else if searchText.isEmpty {
                    EmptyStateView("No Users", systemImage: "person.2")
                } else {
                    ContentUnavailableView.search(text: searchText)
                }
            }
        }
        .navigationTitle("Users")
        .motion(Motion.smooth, value: filtered.map(\.id))
        .motion(Motion.smooth, value: isLoading)
        .searchable(text: $searchText, prompt: "Search")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New User", systemImage: "plus") { showsNew = true }
            }
        }
        .sheet(isPresented: $showsNew) {
            NewUserSheet { await load() }
        }
        .refreshableWithHaptics { await load() }
        .task { await load() }
    }

    private var filtered: [User] {
        searchText.isEmpty ? users : users.filter { $0.username.localizedStandardContains(searchText) }
    }

    private func load() async {
        guard let client = session.client else { return }
        do {
            users = try await client.users()
            error = nil
        } catch {
            // Interrupted by a tab switch: the list isn't empty, the next appearance reloads it.
            if Task.isCancelled { return }
            self.error = error.logged()
        }
        isLoading = false
    }
}
