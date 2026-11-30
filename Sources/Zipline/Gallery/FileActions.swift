import Foundation
import Observation
import os
import UIKit
import ZiplineKit
import ZiplineUI

/// File actions shared by the gallery and the viewer: also refreshes the list after the server call.
/// `toast` and `errorMessage` must be bound to the presenting view.
@MainActor @Observable final class FileActions {
    let session: SessionManager
    let services: AppServices
    let model: FileListModel

    var toast: String?
    var errorMessage: String?
    private(set) var isWorking = false

    init(session: SessionManager, services: AppServices, model: FileListModel) {
        self.session = session
        self.services = services
        self.model = model
    }

    func publicURL(for file: ZiplineFile) -> URL? {
        session.client?.publicURL(for: file, routes: services.webSettings)
    }

    /// The links are put on the clipboard one per line.
    func copyLinks(_ files: [ZiplineFile]) {
        let links = files.compactMap { publicURL(for: $0)?.absoluteString }
        guard !links.isEmpty else { return }
        UIPasteboard.general.string = links.joined(separator: "\n")
        toast = Formatters.copiedLinks(links.count)
    }

    @discardableResult
    func setFavorite(_ files: [ZiplineFile], _ favorite: Bool) async -> Bool {
        await run { client throws(ZiplineError) in
            try await client.setFavorite(files.map(\.id), favorite)
            Motion.animate(Motion.snappy) {
                for var file in files {
                    file.favorite = favorite
                    self.model.replace(file)
                }
            }
            Logger.ui.info("Favorite: \(favorite), files \(files.count)")
            self.toast = favorite ? "Added to Favorites" : "Removed from Favorites"
        }
    }

    @discardableResult
    func move(_ files: [ZiplineFile], toFolder folderID: String) async -> Bool {
        await run { client throws(ZiplineError) in
            try await client.moveFiles(files.map(\.id), toFolder: folderID)
            if let shown = self.model.query.folderID, shown != folderID {
                // A file moved elsewhere drops out of a folder's list.
                Motion.animate { self.model.remove(ids: Set(files.map(\.id))) }
            } else {
                for var file in files {
                    file.folderId = folderID
                    self.model.replace(file)
                }
            }
            Logger.ui.info("Moved: files \(files.count)")
            self.toast = "Moved"
        }
    }

    /// Permanent deletion (from storage too).
    @discardableResult
    func delete(_ files: [ZiplineFile]) async -> Bool {
        await run { client throws(ZiplineError) in
            try await client.deleteFiles(files.map(\.id), alsoFromStorage: true)
            Motion.animate { self.model.remove(ids: Set(files.map(\.id))) }
            Logger.ui.info("Deleted: files \(files.count)")
            self.toast = "\(files.count.counted("file")) deleted"
        }
    }

    @discardableResult
    func update(_ file: ZiplineFile, _ patch: FilePatch) async -> Bool {
        await run { client throws(ZiplineError) in
            self.model.replace(try await client.updateFile(id: file.id, patch))
            Logger.ui.info("File edited: \(file.id, privacy: .public)")
        }
    }

    private func run(_ work: (ZiplineClient) async throws(ZiplineError) -> Void) async -> Bool {
        guard let client = session.client, !isWorking else { return false }
        isWorking = true
        defer { isWorking = false }
        do throws(ZiplineError) {
            try await work(client)
            return true
        } catch {
            if let shown = error.logged() { errorMessage = shown.userMessage }
            return false
        }
    }
}
