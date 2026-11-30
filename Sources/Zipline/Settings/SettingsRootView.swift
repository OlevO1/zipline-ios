import os
import SwiftUI
import ZiplineKit
import ZiplineUI

struct SettingsRootView: View {
    @Environment(SessionManager.self) private var session
    @State private var path: [SettingsRoute] = []
    @State private var showsSignOut = false

    init() {}

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    ProfileHeader()
                }
                Section {
                    NavigationLink(value: SettingsRoute.profile) { Label("Account", systemImage: "person.crop.circle") }
                    NavigationLink(value: SettingsRoute.stats) { Label("Statistics", systemImage: "chart.bar") }
                    NavigationLink(value: SettingsRoute.tags) { Label("Tags", systemImage: "tag") }
                    NavigationLink(value: SettingsRoute.uploadDefaults) { Label("Upload", systemImage: "square.and.arrow.up") }
                    NavigationLink(value: SettingsRoute.security) { Label("Security", systemImage: "lock") }
                    NavigationLink(value: SettingsRoute.exports) { Label("Data Export", systemImage: "archivebox") }
                }
                .tint(Theme.accent)
                if session.credentials?.role.isAdmin == true {
                    Section {
                        NavigationLink(value: SettingsRoute.admin) { Label("Admin", systemImage: "wrench.and.screwdriver") }
                    }
                    .tint(Theme.accent)
                }
                Section {
                    NavigationLink(value: SettingsRoute.server) { Label("Server", systemImage: "server.rack") }
                        .tint(Theme.accent)
                    AboutView { path.append(.diagnostics) }
                    Link(destination: AboutView.repository) {
                        Label { Text("GitHub") } icon: { Image(systemName: "chevron.left.forwardslash.chevron.right").foregroundStyle(Theme.accent) }
                    }
                    .tint(.primary)
                }
                Section {
                    Button("Sign Out", role: .destructive) { showsSignOut = true }
                        .confirmationDialog("Sign Out?", isPresented: $showsSignOut, titleVisibility: .visible) {
                            Button("Sign Out", role: .destructive, action: signOut)
                        } message: {
                            Text("The token stays valid on the server.")
                        }
                        .sensoryFeedback(.warning, trigger: showsSignOut) { _, new in new }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Settings")
            .navigationDestination(for: SettingsRoute.self) { SettingsDestination(route: $0) }
        }
    }

    private func signOut() {
        Logger.ui.info("Sign out (by user)")
        session.signOut()
    }
}
