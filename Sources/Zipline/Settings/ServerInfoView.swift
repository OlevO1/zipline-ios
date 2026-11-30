import SwiftUI
import ZiplineKit
import ZiplineUI

struct ServerInfoView: View {
    @Environment(SessionManager.self) private var session
    @State private var version: VersionInfo?
    @State private var error: ZiplineError?

    var body: some View {
        List {
            if let error {
                ErrorBanner(error) { Task { await load() } }
            }
            LabeledContent("Address", value: session.credentials?.server.absoluteString ?? "")
            if let version {
                LabeledContent("Version", value: "Zipline \(version.version)")
                if let latest = version.latest, version.isLatest == false || (version.isLatest == nil && latest != version.version) {
                    Text("Available: \(latest)")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Server")
        .motion(Motion.smooth, value: version == nil)
        .task { await load() }
    }

    private func load() async {
        guard let client = session.client else { return }
        do {
            version = try await client.version()
            error = nil
        } catch {
            self.error = error.logged()
        }
    }
}
