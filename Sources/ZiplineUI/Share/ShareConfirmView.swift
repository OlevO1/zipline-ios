import SwiftUI
import ZiplineKit
import ZiplinePlatform

/// Confirming the share: asks whether to upload to Zipline. Until the user taps
/// the button, nothing is uploaded.
struct ShareConfirmView: View {
    let payload: SharedPayload
    let credentials: Credentials
    let client: ZiplineClient
    let config: ServerPublicConfig?
    @Binding var plan: SharePlan
    @Binding var options: UploadOptions
    let confirm: () -> Void
    let cancel: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(plan.title)
                            .font(.title2.bold())
                        Text("\(credentials.server.host() ?? "") · \(credentials.username)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                if !payload.files.isEmpty {
                    Section {
                        ForEach(plan.uploadable, id: \.fileURL) { source in
                            ShareFileRow(source: source, tooLargeLimit: nil)
                        }
                        ForEach(plan.oversized, id: \.fileURL) { source in
                            ShareFileRow(source: source, tooLargeLimit: config?.files.maxFileSize)
                        }
                    } footer: {
                        Text(Formatters.itemSummary(count: plan.uploadable.count, bytes: plan.uploadableBytes))
                            .numericStyle()
                    }
                }

                if !payload.webURLs.isEmpty {
                    Section {
                        ForEach(payload.webURLs, id: \.self) { url in
                            Text(url.absoluteString)
                                .font(.callout)
                                .lineLimit(3)
                        }
                        Picker("Link Action", selection: $plan.linkMode) {
                            ForEach(SharePlan.LinkMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .sensoryFeedback(.selection, trigger: plan.linkMode)
                        .labelsHidden()
                    }
                }

                if !payload.texts.isEmpty {
                    Section {
                        ForEach(payload.texts, id: \.self) { text in
                            Text(text)
                                .font(.callout)
                                .lineLimit(3)
                        }
                    }
                }

                if payload.failedCount > 0 {
                    Section {
                        Text("Couldn't read \(payload.failedCount.counted("item")).")
                            .fieldErrorStyle()
                    }
                }

                if let config {
                    Section {
                        DisclosureGroup("Settings") {
                            UploadOptionsForm(
                                options: $options,
                                config: config,
                                client: client,
                                showsFilename: plan.uploadable.count == 1 && payload.texts.isEmpty
                            )
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: cancel)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: confirm) {
                    Text(plan.actionTitle)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accentFill)
                .controlSize(.large)
                .disabled(!plan.canProceed || !UploadOptions.isValidPassword(options.password))
                .padding(Theme.spacing)
                .background(Theme.groupedBackground)
            }
        }
    }
}

/// Row of one shared file: thumbnail, name, size; a too large file is flagged.
private struct ShareFileRow: View {
    let source: UploadSource
    /// If not nil, the file is too large: this is the server's limit (e.g. "100mb").
    let tooLargeLimit: String?

    var body: some View {
        HStack(spacing: 12) {
            LocalThumbnail(source: source, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(source.filename)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let tooLargeLimit {
                    Text("Too large (max. \(limitText(tooLargeLimit)))")
                        .fieldErrorStyle()
                } else {
                    Text(Formatters.size(source.size))
                        .font(.footnote)
                        .numericStyle()
                        .foregroundStyle(.secondary)
                }
            }
        }
        .opacity(tooLargeLimit == nil ? 1 : 0.6)
        .accessibilityElement(children: .combine)
    }

    private func limitText(_ limit: String) -> String {
        ByteSize.parse(limit).map(Formatters.size) ?? limit
    }
}
