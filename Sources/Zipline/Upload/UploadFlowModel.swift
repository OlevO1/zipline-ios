import Foundation
import Observation
import PhotosUI
import SwiftUI
import UIKit
import ZiplineKit
import ZiplinePlatform
import ZiplineUI

/// The flow behind the "+" menu: choose a source → prepare (temp copy) → upload sheet.
/// The pickers and the sheet are attached to the gallery screen (`uploadPresentations`), not to the toolbar button.
@MainActor @Observable final class UploadFlowModel {
    var showsPhotos = false
    var showsFiles = false
    var photoItems: [PhotosPickerItem] = []
    var staged: StagedUpload?
    var errorMessage: String?
    private(set) var isStaging = false
    /// The default in effect when the Photos picker was opened (HEIC → JPEG).
    private(set) var compatibleImages = true

    /// The most recently presented items, so they can be deleted when the sheet closes.
    private var presented: StagedUpload?
    private var didEnqueue = false

    func pickPhotos() {
        compatibleImages = CredentialStore.shared.uploadDefaults().compatibleImages
        showsPhotos = true
    }

    func pickFiles() {
        showsFiles = true
    }

    /// Image or text from the clipboard (the system asks before pasting).
    func paste() {
        let pasteboard = UIPasteboard.general
        if pasteboard.hasImages, let image = pasteboard.image {
            stage { () throws(ZiplineError) in StagedUpload(sources: [try UploadStaging.stage(image: image)], failedCount: 0) }
        } else if pasteboard.hasStrings, let text = pasteboard.string, !text.isEmpty {
            stage { () throws(ZiplineError) in StagedUpload(sources: [try UploadStaging.stage(text: text)], failedCount: 0) }
        } else {
            errorMessage = "There is no image or text on the clipboard."
        }
    }

    func photosChanged() {
        let items = photoItems
        guard !items.isEmpty else { return }
        photoItems = []
        stage {
            var sources: [UploadSource] = []
            for item in items {
                if let source = try? await UploadStaging.stage(item) { sources.append(source) }
            }
            return StagedUpload(sources: sources, failedCount: items.count - sources.count)
        }
    }

    func filesImported(_ result: Result<[URL], any Error>) {
        guard case .success(let urls) = result, !urls.isEmpty else { return }
        stage {
            // Copying is disk work: it doesn't run on the main thread.
            let sources = await Task.detached {
                urls.compactMap { try? UploadStaging.stage(fileAt: $0) }
            }.value
            return StagedUpload(sources: sources, failedCount: urls.count - sources.count)
        }
    }

    /// When "Upload" is pressed: the files belong to the queue, closing no longer deletes them.
    func enqueued() {
        didEnqueue = true
    }

    /// The upload sheet closed. On Cancel or swipe-down the prepared copies are deleted.
    func sheetDismissed() {
        defer {
            presented = nil
            didEnqueue = false
        }
        guard !didEnqueue, let presented else { return }
        presented.sources.forEach(UploadStaging.remove)
    }

    private func stage(_ work: @escaping () async throws(ZiplineError) -> StagedUpload) {
        guard !isStaging else { return }
        isStaging = true
        Task {
            defer { isStaging = false }
            do throws(ZiplineError) {
                let result = try await work()
                if result.sources.isEmpty {
                    errorMessage = "Couldn't read the selected items."
                } else {
                    presented = result
                    staged = result
                }
            } catch {
                if let shown = error.logged() { errorMessage = shown.userMessage }
            }
        }
    }
}
