import SwiftUI
import ZiplineKit
import ZiplineUI

struct SecurityView: View {
    @Environment(SessionManager.self) private var session
    @State private var totp: TOTPState?
    @State private var error: ZiplineError?
    @State private var showsEnable = false
    @State private var showsDisable = false

    var body: some View {
        List {
            Section("Two-Factor Authentication") {
                if let error {
                    ErrorBanner(error)
                }
                switch totp {
                case .enabled:
                    LabeledContent("Status", value: "On")
                    Button("Turn Off", role: .destructive) { showsDisable = true }
                case .enrollment:
                    LabeledContent("Status", value: "Off")
                    Button("Turn On") { showsEnable = true }
                case nil:
                    if error == nil { ProgressView() }
                }
            }
            Section {
                // With passkeys disabled the server returns 404, so the row isn't shown either.
                if session.serverConfig?.mfa.passkeys == true {
                    NavigationLink("Passkeys", value: SettingsRoute.passkeys)
                }
                NavigationLink("Sessions", value: SettingsRoute.sessions)
                NavigationLink("Linked Accounts", value: SettingsRoute.linkedAccounts)
                NavigationLink("API Token", value: SettingsRoute.apiToken)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Security")
        .motion(Motion.smooth, value: totp == nil)
        .sheet(isPresented: $showsEnable) {
            if case .enrollment(let secret, let qrCodeDataURL) = totp {
                TOTPEnableSheet(secret: secret, qrCodeDataURL: qrCodeDataURL) { await load() }
            }
        }
        .sheet(isPresented: $showsDisable) {
            TOTPDisableSheet { await load() }
        }
        .task { await load() }
    }

    private func load() async {
        guard let client = session.client else { return }
        do {
            totp = try await client.totpState()
            error = nil
        } catch {
            self.error = error.logged()
        }
    }
}
