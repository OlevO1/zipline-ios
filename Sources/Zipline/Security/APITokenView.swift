import os
import SwiftUI
import ZiplineKit
import ZiplineUI

struct APITokenView: View {
    @Environment(SessionManager.self) private var session
    @State private var error: ZiplineError?
    @State private var showsReset = false
    @State private var isWorking = false
    @State private var toast: String?

    var body: some View {
        List {
            if let error {
                ErrorBanner(error)
            }
            Section {
                // The token never appears on screen, it only goes to the clipboard.
                Button("Copy Token") { Task { await copy() } }
            } footer: {
                Text("Any program with this token can upload on your behalf.")
            }
            Section {
                Button("Reset Token", role: .destructive) { showsReset = true }
                    .confirmationDialog("Reset Token?", isPresented: $showsReset, titleVisibility: .visible) {
                        Button("Reset Token", role: .destructive) { Task { await reset() } }
                    } message: {
                        Text("Every program using the old token (such as ShareX) will be signed out. This app gets the new token automatically.")
                    }
                    .sensoryFeedback(.warning, trigger: showsReset) { _, new in new }
            }
        }
        .listStyle(.insetGrouped)
        .disabled(isWorking)
        .navigationTitle("API Token")
        .toast($toast)
    }

    private func copy() async {
        guard let client = session.client else { return }
        do {
            UIPasteboard.general.copySecret(try await client.token())
            toast = "Token copied"
        } catch {
            self.error = error.logged()
        }
    }

    private func reset() async {
        guard let client = session.client else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            let token = try await client.resetToken()
            try session.replaceToken(token)
            Logger.ui.info("API token reset, new token set")
            error = nil
            toast = "New token set"
        } catch {
            self.error = error.logged()
        }
    }
}
