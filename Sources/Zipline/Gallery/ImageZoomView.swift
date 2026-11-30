import SwiftUI
import UIKit
import ZiplineKit
import ZiplinePlatform
import ZiplineUI

/// Zoomable image: pinch and double tap. A single tap calls `onTap`.
struct ImageZoomView: View {
    let file: ZiplineFile
    let client: ZiplineClient
    /// For a password-protected file, the token obtained after unlocking.
    let accessToken: String?
    let onTap: () -> Void
    /// The server signalled with 3018 that a password is required (search results carry no password flag).
    var onLocked: () -> Void = {}

    @State private var image: UIImage?
    @State private var error: ZiplineError?

    var body: some View {
        ZStack {
            if let image {
                ZoomableImage(image: image, onTap: onTap)
                    .accessibilityLabel(file.name)
                    .accessibilityAddTraits(.isImage)
            } else if let error {
                ErrorPage(message: error.userMessage, retry: { Task { await load() } })
            } else if let preview = ImageLoader.shared.cachedPreview(for: request) {
                // The grid's smaller image until the full one arrives (so the zoom transition doesn't open into black).
                Image(uiImage: preview)
                    .resizable()
                    .scaledToFit()
                    .accessibilityHidden(true)
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .motion(Motion.smooth, value: image == nil)
        .motion(Motion.smooth, value: error)
        .task(id: file.id) { await load() }
        // A paged-away page shouldn't keep the 4096 px image; when paging back it comes from the memory cache.
        .onDisappear { image = nil }
    }

    private var request: URLRequest {
        client.urlRequest(client.rawRequest(fileID: file.id, accessToken: accessToken))
    }

    private func load() async {
        error = nil
        do throws(ZiplineError) {
            // The full image is downloaded; the decoding cap protects memory for large photos.
            image = try await ImageLoader.shared.image(for: request, maxPixelSize: 4096)
        } catch {
            if error == .cancelled { return }
            if case .api(_, 3018?, _) = error { onLocked(); return }
            self.error = error.logged()
        }
    }
}

/// `UIScrollView` for native zooming: SwiftUI has no equivalent that can be embedded in a pager.
private struct ZoomableImage: UIViewRepresentable {
    let image: UIImage
    let onTap: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onTap: onTap)
    }

    func makeUIView(context: Context) -> UIScrollView {
        let scrollView = UIScrollView()
        scrollView.delegate = context.coordinator
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = 5
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.backgroundColor = .clear

        let imageView = context.coordinator.imageView
        imageView.contentMode = .scaleAspectFit
        imageView.image = image
        imageView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            imageView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            imageView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            imageView.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor),
        ])

        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        let singleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.singleTapped))
        singleTap.require(toFail: doubleTap)
        scrollView.addGestureRecognizer(doubleTap)
        scrollView.addGestureRecognizer(singleTap)
        return scrollView
    }

    func updateUIView(_ scrollView: UIScrollView, context: Context) {
        context.coordinator.onTap = onTap
        if context.coordinator.imageView.image !== image {
            context.coordinator.imageView.image = image
            scrollView.zoomScale = 1
        }
    }

    @MainActor final class Coordinator: NSObject, UIScrollViewDelegate {
        let imageView = UIImageView()
        var onTap: () -> Void

        init(onTap: @escaping () -> Void) {
            self.onTap = onTap
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            imageView
        }

        /// The zoom is at a limit (1× initially).
        private var isAtLimit = true

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            // UIKit view, there's no `.sensoryFeedback` here: a soft impact on reaching 1× or 5×.
            let atLimit = scrollView.zoomScale <= scrollView.minimumZoomScale + 0.01
                || scrollView.zoomScale >= scrollView.maximumZoomScale - 0.01
            if atLimit && !isAtLimit {
                UIImpactFeedbackGenerator(style: .soft, view: scrollView).impactOccurred()
            }
            isAtLimit = atLimit
        }

        @objc func singleTapped() {
            onTap()
        }

        @objc func doubleTapped(_ recognizer: UITapGestureRecognizer) {
            guard let scrollView = recognizer.view as? UIScrollView else { return }
            if scrollView.zoomScale > 1 {
                scrollView.setZoomScale(1, animated: true)
            } else {
                let point = recognizer.location(in: imageView)
                let size = CGSize(width: scrollView.bounds.width / 2.5, height: scrollView.bounds.height / 2.5)
                let rect = CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height)
                scrollView.zoom(to: rect, animated: true)
            }
        }
    }
}
