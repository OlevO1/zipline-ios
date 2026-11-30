import SwiftUI
import ZiplineKit
import ZiplinePlatform

/// Hidden measurement screen (Settings → About, 7 taps): the state of the on-device spikes.
public struct DiagnosticsView: View {
    private let session: SessionManager

    @State private var keychain: [DiagnosticsResult] = []
    @State private var server = "http://"
    @State private var network: DiagnosticsResult?
    @State private var isProbing = false
    @State private var memoryRefresh = 0

    public init(session: SessionManager) {
        self.session = session
    }

    public var body: some View {
        List {
            Section("Session") {
                LabeledContent("Signed In", value: session.credentials.map { "\($0.username) · \($0.server.host ?? "?")" } ?? "no")
                LabeledContent("Shared Storage Mode", value: CredentialStore.sharingMode.rawValue)
                LabeledContent("Native Passkey", value: PasskeyAuthenticator.isAvailable ? "on" : "off")
            }
            Section("S2 – Keychain Sharing") {
                Button("Write Probes") { keychain = DiagnosticsRunner.writeKeychainProbes() }
                Button("Read Probes") { keychain = DiagnosticsRunner.readKeychainProbes() }
                ForEach(keychain) { row($0) }
            }
            Section("S5 – Memory") {
                LabeledContent("App Footprint", value: "\(DiagnosticsRunner.memoryFootprintMB) MB")
                LabeledContent("Share Peak", value: DiagnosticsRunner.shareExtensionPeak ?? "not measured yet")
                Button("Refresh") { memoryRefresh += 1 }
            }
            .id(memoryRefresh)
            Section("S6 – Local Server (http)") {
                TextField("http://192.168.1.10:3000", text: $server)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Send Request") {
                    isProbing = true
                    Task {
                        network = await DiagnosticsRunner.probeServer(server)
                        isProbing = false
                    }
                }
                .disabled(isProbing)
                if let network { row(network) }
            }
        }
        .navigationTitle("Diagnostics")
    }

    private func row(_ result: DiagnosticsResult) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(result.id, systemImage: result.ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(result.ok ? .green : .red)
            Text(result.detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(result.id): \(result.ok ? "succeeded" : "failed"), \(result.detail)")
    }
}
