import SwiftUI
import ZiplineKit
import ZiplineUI

/// Authenticated download to a temp file, then a `ShareLink` for the file (folder ZIP export, data export).
struct DownloadShareSheet: View {
    @Environment(SessionManager.self) private var session
    @Environment(\.dismiss) private var dismiss
    let request: HTTPRequest
    let filename: String
    let progressTitle: String
    @State private var fileURL: URL?
    @State private var error: ZiplineError?

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let fileURL {
                    ShareLink(item: fileURL) {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accentFill)
                    .controlSize(.large)
                } else if let error {
                    ErrorBanner(error) { Task { await download() } }
                } else {
                    ProgressView(progressTitle)
                }
            }
            .padding()
            .motion(Motion.smooth, value: fileURL)
            .motion(Motion.smooth, value: error)
            .sensoryFeedback(.success, trigger: fileURL) { _, new in new != nil }
            .navigationTitle(filename)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .task { await download() }
        }
        // The downloaded ZIP / export is deleted on dismissal (along with its own subfolder).
        .onDisappear {
            if let fileURL { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }
        }
        .presentationDetents([.medium])
    }

    private func download() async {
        guard let client = session.client else { return }
        error = nil
        do throws(ZiplineError) {
            fileURL = try await FileDownloader.download(request, as: filename, client: client, timeout: 600)
        } catch {
            self.error = error.logged()
        }
    }
}
