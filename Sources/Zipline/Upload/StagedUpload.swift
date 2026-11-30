import Foundation
import ZiplineKit

/// Items prepared for upload (copied to temp); the upload sheet is bound to this.
struct StagedUpload: Identifiable {
    let id = UUID()
    let sources: [UploadSource]
    /// What couldn't be read.
    let failedCount: Int
}
