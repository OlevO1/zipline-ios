import os
import SwiftUI
import UIKit
import ZiplineKit
import ZiplinePlatform
import ZiplineUI

/// The "Zipline" entry of the share sheet. The appex entry point is Foundation's `_NSExtensionMain`, which
/// instantiates the Info.plist's `NSExtensionPrincipalClass`: hence the ObjC name and the linker flag (Package.swift).
///
/// The controller only reads and presents. It starts no upload: the confirmation view does that when the user taps the button.
@objc(ShareViewController)
final class ShareViewController: UIViewController {
    private let session = SessionManager.live()
    private var memorySampler: Task<Void, Never>?
    private var loading: Task<Void, Never>?

    override func viewDidLoad() {
        super.viewDidLoad()
        Logger.share.info("share started")
        view.backgroundColor = .systemBackground
        isModalInPresentation = true
        show(ShareLoadingView { [weak self] in self?.close(cancelled: true) })

        // S5: the memory peak shows on the app's Diagnostics screen.
        memorySampler = Task {
            while !Task.isCancelled {
                DiagnosticsRunner.recordShareExtensionMemory()
                try? await Task.sleep(for: .seconds(1))
            }
        }

        // The sign-in is restored synchronously (when signed out this empties the temp folder, so it runs before loading);
        // we don't wait for the server config: the confirmation view picks it up if it arrives later.
        session.restoreCredentials()
        Task { await session.reloadServerConfig() }

        loading = Task {
            UploadStaging.removeStale()
            let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
            let compatibleImages = CredentialStore.shared.uploadDefaults().compatibleImages
            let payload = await SharedItemLoader.load(items, compatibleImages: compatibleImages)
            guard !Task.isCancelled else { return }
            let signedIn = self.session.credentials != nil
            Logger.share.info("loaded: files \(payload.files.count), links \(payload.webURLs.count), texts \(payload.texts.count), failed \(payload.failedCount); signed in: \(signedIn)")
            showConfirmation(payload)
        }
    }

    private func showConfirmation(_ payload: SharedPayload) {
        show(ShareRootView(payload: payload, session: session,
                           onFinish: { [weak self] in self?.close(cancelled: false) },
                           onCancel: { [weak self] in self?.close(cancelled: true) }))
    }

    /// Deletes the temp files after both success and Cancel; on Cancel the host app gets the cancellation back.
    private func close(cancelled: Bool) {
        loading?.cancel()
        memorySampler?.cancel()
        Logger.share.info("share ended (\(cancelled ? "cancelled" : "done", privacy: .public)), memory: \(DiagnosticsRunner.memoryFootprintMB) MB")
        UploadStaging.removeAll()
        if cancelled {
            extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
        } else {
            extensionContext?.completeRequest(returningItems: [])
        }
    }

    private func show(_ root: some View) {
        for child in children {
            child.willMove(toParent: nil)
            child.view.removeFromSuperview()
            child.removeFromParent()
        }
        let host = UIHostingController(rootView: root)
        host.view.tintColor = Theme.accentUIColor
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }
}

/// While loading: the user can close the share sheet here too.
private struct ShareLoadingView: View {
    let cancel: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel", action: cancel)
                Spacer()
            }
            .padding()
            LoadingView()
        }
    }
}
