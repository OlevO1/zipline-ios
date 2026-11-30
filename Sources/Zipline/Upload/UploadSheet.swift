import os
import SwiftUI
import ZiplineKit
import ZiplinePlatform
import ZiplineUI

/// The pre-upload sheet for the selected items. The settings start from the saved defaults
/// and are changed for this upload only.
struct UploadSheet: View {
    let staged: StagedUpload
    let services: AppServices
    /// When "Upload" is pressed: from then on the files belong to the queue.
    let didEnqueue: () -> Void

    @Environment(SessionManager.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var options = UploadOptions()

    private var totalBytes: Int64 {
        staged.sources.reduce(0) { $0 + $1.size }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ScrollView(.horizontal) {
                        HStack(spacing: Theme.smallSpacing) {
                            ForEach(staged.sources, id: \.fileURL) { source in
                                LocalThumbnail(source: source, size: 72)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    Text(Formatters.itemSummary(count: staged.sources.count, bytes: totalBytes))
                        .numericStyle()
                        .foregroundStyle(.secondary)
                    if staged.failedCount > 0 {
                        Text("Couldn't read \(staged.failedCount.counted("item")).")
                            .fieldErrorStyle()
                    }
                }
                if let config = session.serverConfig, let client = session.client {
                    Section {
                        DisclosureGroup("Settings") {
                            UploadOptionsForm(
                                options: $options,
                                config: config,
                                client: client,
                                showsFilename: staged.sources.count == 1
                            )
                        }
                    } footer: {
                        Text("Expiration: \(options.expiry.title) · Format: \(options.format?.title ?? "Server Default")")
                    }
                }
                Section {
                    Button(action: upload) {
                        Text("Upload")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accentFill)
                    .controlSize(.large)
                    .disabled(!UploadOptions.isValidPassword(options.password))
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
            .navigationTitle("Upload")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: dismiss.callAsFunction)
                }
            }
        }
        .onAppear(perform: loadDefaults)
    }

    private func loadDefaults() {
        var defaults = CredentialStore.shared.uploadDefaults()
        // The saved default is also adjusted to the server's limit.
        defaults.expiry = defaults.expiry.clamped(maxExpiration: session.serverConfig?.files.maxExpiration)
        options = defaults
    }

    private func upload() {
        Logger.ui.info("Upload started: items \(staged.sources.count), bytes \(totalBytes)")
        didEnqueue()
        services.queue.enqueue(staged.sources, options: options)
        dismiss()
    }
}
