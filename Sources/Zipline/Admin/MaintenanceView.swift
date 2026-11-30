import SwiftUI
import ZiplineKit
import ZiplineUI

struct MaintenanceView: View {
    @Environment(SessionManager.self) private var session
    @State private var pending: MaintenanceAction?
    @State private var rerunsThumbnails = false
    @State private var error: ZiplineError?
    @State private var isWorking = false
    @State private var toast: String?

    var body: some View {
        List {
            if let error {
                ErrorBanner(error)
            }
            Section {
                Button("Delete Temporary Files") { pending = .clearTemp }
                Button("Empty (0-Byte) Files") { Task { await countZeros() } }
                Button("Recalculate Sizes") { pending = .requerySizes }
            }
            Section {
                Toggle("Regenerate", isOn: $rerunsThumbnails)
                Button("Generate Thumbnails") { pending = .thumbnails(rerun: rerunsThumbnails) }
            }
        }
        .listStyle(.insetGrouped)
        .disabled(isWorking)
        .overlay {
            if isWorking { ProgressView() }
        }
        .navigationTitle("Maintenance")
        .motion(Motion.snappy, value: isWorking)
        .confirmationDialog(pending?.title ?? "", item: $pending, titleVisibility: .visible) { action in
            Button(action.confirmTitle, role: action.isDestructive ? .destructive : nil) {
                Task { await run(action) }
            }
        }
        .sensoryFeedback(.warning, trigger: pending) { _, new in new?.isDestructive == true }
        .toast($toast)
    }

    /// Count first; deletes only after confirmation.
    private func countZeros() async {
        guard let client = session.client else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            let count = try await client.zeroByteFiles().count
            error = nil
            if count == 0 {
                toast = "No empty files"
            } else {
                pending = .clearZeros(count: count)
            }
        } catch {
            self.error = error.logged()
        }
    }

    private func run(_ action: MaintenanceAction) async {
        guard let client = session.client else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            switch action {
            case .clearTemp: try await client.clearTempFiles()
            case .clearZeros: try await client.deleteZeroByteFiles()
            case .requerySizes: try await client.requerySizes()
            case .thumbnails(let rerun): try await client.generateThumbnails(rerun: rerun)
            }
            error = nil
            toast = action.doneMessage
        } catch {
            self.error = error.logged()
        }
    }
}
