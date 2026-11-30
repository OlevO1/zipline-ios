import ImageIO
import SwiftUI
import ZiplineKit

/// Thumbnail of a local file waiting to upload: images are downsampled with ImageIO (the full image never goes into memory),
/// otherwise an icon. Decorative: the row provides the label.
public struct LocalThumbnail: View {
    private let source: UploadSource
    private let size: CGFloat

    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?

    public init(source: UploadSource, size: CGFloat) {
        self.source = source
        self.size = size
    }

    public var body: some View {
        ZStack {
            Theme.placeholderBackground
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: symbol)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: 6))
        .accessibilityHidden(true)
        .task(id: source.fileURL) { await load() }
    }

    private var symbol: String {
        if source.mimeType.hasPrefix("image/") { return "photo" }
        if source.mimeType.hasPrefix("video/") { return "film" }
        if source.mimeType.hasPrefix("audio/") { return "waveform" }
        if source.mimeType.hasPrefix("text/") { return "doc.text" }
        return "doc"
    }

    private func load() async {
        guard source.mimeType.hasPrefix("image/") else { return }
        let url = source.fileURL
        let maxPixelSize = size * displayScale
        let cgImage = await Task.detached(priority: .utility) {
            Self.downsample(url, maxPixelSize: maxPixelSize)
        }.value
        if let cgImage { image = UIImage(cgImage: cgImage) }
    }

    private nonisolated static func downsample(_ url: URL, maxPixelSize: CGFloat) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
