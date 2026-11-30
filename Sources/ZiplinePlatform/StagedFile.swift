import CoreTransferable
import Foundation
import UniformTypeIdentifiers
import ZiplineKit

/// For `PhotosPickerItem.loadTransferable`: copies the received file into the staging folder right away.
public struct StagedFile: Transferable, Sendable {
    public let source: UploadSource

    public static var transferRepresentation: some TransferRepresentation {
        // .data, not .item: .item would also accept the Live Photo bundle (a directory), which can't be uploaded
        FileRepresentation(importedContentType: .data) { received in
            // the system deletes the original after the callback, so we copy synchronously
            StagedFile(source: try UploadStaging.copy(received.file, named: received.file.lastPathComponent))
        }
    }
}
