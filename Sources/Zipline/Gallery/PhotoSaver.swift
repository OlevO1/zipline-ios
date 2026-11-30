import Photos

/// Saving a downloaded image or video to Photos (with add-only permission).
enum PhotoSaver {
    /// nil on success, otherwise the error message to display.
    static func save(_ fileURL: URL, isVideo: Bool) async -> String? {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            return "No access to Photos. You can allow it in the Settings app."
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: isVideo ? .video : .photo, fileURL: fileURL, options: nil)
            }
            return nil
        } catch {
            return "Couldn't save to Photos."
        }
    }
}
