import SwiftUI
import ZiplineKit
import ZiplineUI

/// Text file preview: at most the first 200 KB, monospace, selectable.
/// A `Text` lays out the whole string at once on the main thread, so it can't be larger.
struct TextFileView: View {
    let file: ZiplineFile
    let client: ZiplineClient
    let accessToken: String?
    /// The server signalled with 3018 that a password is required (search results carry no password flag).
    var onLocked: () -> Void = {}

    private static let limit: Int64 = 200 * 1024

    @State private var text: String?
    @State private var error: ZiplineError?

    var body: some View {
        ZStack {
            if let text {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(text)
                            .font(.footnote)
                            .monospaced()
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if file.size > Self.limit {
                            Text("Only the first 200 KB is shown.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding()
                }
            } else if let error {
                ErrorPage(message: error.userMessage, retry: { Task { await load() } })
            } else {
                ProgressView()
            }
        }
        .motion(Motion.smooth, value: text == nil)
        .motion(Motion.smooth, value: error)
        .task(id: file.id) { await load() }
    }

    private func load() async {
        error = nil
        var request = client.rawRequest(fileID: file.id, accessToken: accessToken)
        request.headers["Range"] = "bytes=0-\(Self.limit - 1)"
        do throws(ZiplineError) {
            let response = try await client.send(request)
            text = String(decoding: response.body.prefix(Int(Self.limit)), as: UTF8.self)
        } catch {
            if case .api(_, 3018?, _) = error { onLocked(); return }
            self.error = error.logged()
        }
    }
}
