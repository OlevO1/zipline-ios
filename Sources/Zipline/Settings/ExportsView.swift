import SwiftUI
import ZiplineKit
import ZiplineUI

struct ExportsView: View {
    @Environment(SessionManager.self) private var session
    @State private var exports: [UserExport] = []
    @State private var swipeCommits = 0
    @State private var error: ZiplineError?
    @State private var isLoading = true
    @State private var downloading: UserExport?

    var body: some View {
        List {
            if let error {
                ErrorBanner(error) { Task { await load() } }
            }
            Section {
                Button("Start New Export") { Task { await start() } }
            }
            Section {
                ForEach(exports) { export in
                    Button {
                        downloading = export
                    } label: {
                        LabeledContent {
                            Text(export.completed ? "Done" : "In Progress")
                        } label: {
                            Text(export.createdAt.map { Formatters.date($0) } ?? export.id)
                            if let size = export.size, export.completed {
                                Text(Formatters.size(size)).monospacedDigit()
                            }
                        }
                    }
                    .tint(.primary)
                    .disabled(!export.completed)
                    .swipeActions {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            Task { await delete(export) }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if exports.isEmpty, error == nil, isLoading {
                ProgressView()
            }
        }
        .navigationTitle("Data Export")
        .motion(Motion.smooth, value: exports.map(\.id))
        .motion(Motion.smooth, value: isLoading)
        .sensoryFeedback(.commit, trigger: swipeCommits)
        .sheet(item: $downloading) { export in
            if let client = session.client {
                DownloadShareSheet(request: client.exportDownloadRequest(id: export.id),
                                   filename: "zipline-export-\(export.id).zip",
                                   progressTitle: "Downloading…")
            }
        }
        .refreshableWithHaptics { await load() }
        .task(id: hasPending) { await poll() }
    }

    private var hasPending: Bool { exports.contains { !$0.completed } }

    /// Loads, then refreshes every 5 seconds while there is an "In Progress" item. Stops when the view disappears.
    private func poll() async {
        await load()
        while hasPending, !Task.isCancelled {
            try? await Task.sleep(for: .seconds(5))
            if Task.isCancelled { return }
            await load()
        }
    }

    private func load() async {
        guard let client = session.client else { return }
        do {
            exports = try await client.exports()
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.logged()
        }
        isLoading = false
    }

    private func start() async {
        guard let client = session.client else { return }
        do {
            try await client.startExport()
            await load()
        } catch {
            self.error = error.logged()
        }
    }

    private func delete(_ export: UserExport) async {
        swipeCommits += 1
        guard let client = session.client else { return }
        do {
            try await client.deleteExport(id: export.id)
            exports.removeAll { $0.id == export.id }
        } catch {
            self.error = error.logged()
        }
    }
}
