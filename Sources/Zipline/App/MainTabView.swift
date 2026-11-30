import os
import SwiftUI
import UIKit
import ZiplineKit
import ZiplineUI

/// The four tabs. The tab bar is the system one (glass by itself), with the upload status above it.
struct MainTabView: View {
    let session: SessionManager
    let client: ZiplineClient

    @State private var services: AppServices
    @State private var toast: String?
    @State private var showsUploads = false
    @State private var tab = AppTab.gallery
    @State private var uploadSuccesses = 0
    @State private var uploadFailures = 0
    @State private var clearTask: Task<Void, Never>?
    @Environment(\.scenePhase) private var scenePhase

    init(session: SessionManager, client: ZiplineClient) {
        self.session = session
        self.client = client
        _services = State(initialValue: AppServices(client: client, serverConfig: session.serverConfig))
    }

    var body: some View {
        TabView(selection: $tab) {
            Tab("Gallery", systemImage: "photo.on.rectangle.angled", value: AppTab.gallery) {
                GalleryView(session: session, services: services).tint(Color?.none)
            }
            Tab("Folders", systemImage: "folder", value: AppTab.folders) {
                FoldersRootView().tint(Color?.none)
            }
            Tab("Links", systemImage: "link", value: AppTab.links) {
                LinksRootView().tint(Color?.none)
            }
            Tab("Settings", systemImage: "gearshape", value: AppTab.settings) {
                SettingsRootView().tint(Color?.none)
            }
        }
        // Only the tab bar gets the accent: the tabs reset it, since an explicit tint also colors the bar buttons (they stay white).
        .tint(Theme.accent)
        .tabViewBottomAccessory(isEnabled: !services.queue.jobs.isEmpty) {
            UploadStatusAccessory(queue: services.queue, action: showUploads)
        }
        .sheet(isPresented: $showsUploads, onDismiss: clearFinishedUploads) {
            UploadProgressSheet(queue: services.queue)
        }
        .environment(services)
        .toast($toast)
        .sensoryFeedback(.success, trigger: uploadSuccesses)
        .sensoryFeedback(.error, trigger: uploadFailures)
        .task { await loadWebSettings() }
        // After an offline launch the link routes and server config (chunking, limits) stayed nil: fill them in on foregrounding.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task {
                await loadWebSettings()
                if session.serverConfig == nil { await session.reloadServerConfig() }
            }
        }
        // A token exchange brings a new client, and the server's chunking setting arrives after launch.
        .onChange(of: ObjectIdentifier(client)) { configureUploads() }
        .onChange(of: session.serverConfig) { configureUploads() }
        .onChange(of: services.queue.isRunning) { wasRunning, isRunning in
            services.keepAlive(isRunning)
            if isRunning { clearTask?.cancel() }
            if wasRunning && !isRunning { uploadsFinished() }
        }
    }

    private func showUploads() {
        showsUploads = true
    }

    /// The link routes from `/api/server/settings/web` (e.g. "/i", "/go"), if not loaded yet.
    private func loadWebSettings() async {
        if services.webSettings == nil { services.webSettings = try? await client.webSettings() }
    }

    private func configureUploads() {
        services.configure(client: client, serverConfig: session.serverConfig)
    }

    private func clearFinishedUploads() {
        if !services.queue.isRunning { services.queue.clearFinished() }
    }

    private func uploadsFinished() {
        let summary = UploadSummary(jobs: services.queue.jobs)
        Logger.ui.info("Upload round finished: \(summary.finished)/\(summary.total) done, errors \(summary.failed)")
        let links = services.collectFinishedLinks()
        // For a copied link the toast provides the success haptic; if everything was cancelled, there's nothing to signal.
        if summary.failed > 0 { uploadFailures += 1 } else if links.isEmpty, summary.finished > 0 { uploadSuccesses += 1 }
        // The bar shows the result for a moment, then leaves; failed rows stay for Retry.
        clearTask?.cancel()
        clearTask = Task {
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled, !showsUploads { clearFinishedUploads() }
        }
        guard !links.isEmpty else { return }
        UIPasteboard.general.string = links.map(\.absoluteString).joined(separator: "\n")
        toast = Formatters.copiedLinks(links.count)
    }
}

private enum AppTab: Hashable {
    case gallery, folders, links, settings
}
