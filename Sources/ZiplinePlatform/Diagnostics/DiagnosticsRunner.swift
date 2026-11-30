import Foundation
import ZiplineKit

public struct DiagnosticsResult: Sendable, Identifiable {
    public let id: String
    public let ok: Bool
    public let detail: String
}

/// On-device measurements (spikes): S2 keychain sharing, S5 memory, S6 local server.
/// The probe items hold a timestamp or a number, never a secret.
public enum DiagnosticsRunner {
    /// K1, K2, K3: the same three modes `CredentialStore.sharingMode` chooses from.
    private static let probes: [(name: String, mode: CredentialSharingMode, account: String)] = [
        ("K1 default group", .defaultGroup, "probe-k1"),
        ("K2 explicit group", .explicitGroup, "probe-k2"),
        ("K3 App Group", .appGroup, "probe-k3"),
    ]
    private static let peakAccount = "diag-share-peak"

    // MARK: S2

    public static func writeKeychainProbes() -> [DiagnosticsResult] {
        let stamp = Date.now.formatted(Date.FormatStyle(date: .omitted, time: .standard, locale: Locale(identifier: "en_US"))) + " (" + (Bundle.main.bundleIdentifier ?? "?") + ")"
        return [ownGroup] + probes.map { probe -> DiagnosticsResult in
            guard let store = store(probe.mode) else { return DiagnosticsResult(id: probe.name, ok: false, detail: "no TEAMID") }
            do throws(ZiplineError) {
                try store.write(Data(stamp.utf8), account: probe.account)
                return DiagnosticsResult(id: probe.name, ok: true, detail: "written: \(stamp)")
            } catch {
                return DiagnosticsResult(id: probe.name, ok: false, detail: error.userMessage)
            }
        }
    }

    public static func readKeychainProbes() -> [DiagnosticsResult] {
        [ownGroup] + probes.map { probe -> DiagnosticsResult in
            guard let store = store(probe.mode) else { return DiagnosticsResult(id: probe.name, ok: false, detail: "no TEAMID") }
            let value = store.read(probe.account).map { String(decoding: $0, as: UTF8.self) }
            return DiagnosticsResult(id: probe.name, ok: value != nil, detail: value.map { "read: \($0)" } ?? "no such item")
        }
    }

    private static var ownGroup: DiagnosticsResult {
        let group = KeychainStore.defaultAccessGroup()
        return DiagnosticsResult(id: "Own default group", ok: group != nil, detail: group ?? "unreadable")
    }

    /// Without a TEAMID, K2 would write to the default group and just measure K1 again.
    private static func store(_ mode: CredentialSharingMode) -> KeychainStore? {
        mode == .explicitGroup && KeychainStore.teamID == nil ? nil : KeychainStore(mode: mode)
    }

    // MARK: S5

    /// The process's memory footprint (phys_footprint): what the system checks against the extension's ~120 MB limit.
    public static var memoryFootprintMB: Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return status == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : -1
    }

    /// Called by the share extension every second: if the peak grew, saves it to the shared store so the app's
    /// Diagnostics screen can show it. In `.local` mode the app can't see it.
    @MainActor public static func recordShareExtensionMemory() {
        let now = memoryFootprintMB
        guard now > sessionPeakMB else { return }
        sessionPeakMB = now
        let record = "\(now) MB · \(Date.now.formatted(Date.FormatStyle(date: .abbreviated, time: .standard, locale: Locale(identifier: "en_US"))))"
        try? KeychainStore(mode: CredentialStore.sharingMode).write(Data(record.utf8), account: peakAccount)
    }

    @MainActor private static var sessionPeakMB = 0

    /// Memory peak of the latest share, e.g. "41 MB · Nov 29, 2026 at 9:04:10 PM".
    public static var shareExtensionPeak: String? {
        KeychainStore(mode: CredentialStore.sharingMode).read(peakAccount).map { String(decoding: $0, as: UTF8.self) }
    }

    // MARK: S6

    public static func probeServer(_ input: String) async -> DiagnosticsResult {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let base = URL(string: text), base.host != nil,
              let url = URL(string: "/api/server/public", relativeTo: base) else {
            return DiagnosticsResult(id: "S6", ok: false, detail: "Invalid address.")
        }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("ZiplineiOS/diag", forHTTPHeaderField: "User-Agent")
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            return DiagnosticsResult(id: "S6", ok: status == 200, detail: "HTTP \(status)")
        } catch {
            return DiagnosticsResult(id: "S6", ok: false, detail: error.localizedDescription)
        }
    }
}
