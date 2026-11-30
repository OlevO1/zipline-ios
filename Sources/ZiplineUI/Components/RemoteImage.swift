import SwiftUI
import ZiplineKit
import ZiplinePlatform

/// Authenticated image from the server, downsampled to the display size (`ImageLoader`).
/// Decorative: the parent provides the VoiceOver label.
public struct RemoteImage: View {
    private let request: HTTPRequest?
    private let client: ZiplineClient
    private let maxPixelSize: CGFloat
    private let contentMode: ContentMode

    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?
    @State private var failed = false

    /// - Parameter maxPixelSize: the longer side of the display in points; multiplied by the screen scale.
    public init(_ request: HTTPRequest?, client: ZiplineClient, maxPixelSize: CGFloat, contentMode: ContentMode = .fill) {
        self.request = request
        self.client = client
        self.maxPixelSize = maxPixelSize
        self.contentMode = contentMode
    }

    public var body: some View {
        ZStack {
            // An image in memory shows immediately (no spinner or fade when scrolling back).
            if let image = image ?? cached {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else if failed || request == nil {
                Image(systemName: "photo")
                    .font(.title2)
                    .foregroundStyle(.tertiary)
            } else {
                Color.clear
            }
        }
        .accessibilityHidden(true)
        .task(id: request) { await load() }
    }

    private var cached: UIImage? {
        request.flatMap { ImageLoader.shared.cachedImage(for: client.urlRequest($0), maxPixelSize: maxPixelSize * displayScale) }
    }

    private func load() async {
        guard let request else { return }
        failed = false
        if let cached {
            image = cached
            return
        }
        do throws(ZiplineError) {
            let loaded = try await ImageLoader.shared.image(
                for: client.urlRequest(request),
                maxPixelSize: maxPixelSize * displayScale
            )
            // Only an image coming from the network fades in.
            Motion.animate { image = loaded }
        } catch {
            // When scrolling, the cell disappears and the task is cancelled: not an error.
            if error != .cancelled { failed = true }
        }
    }
}
