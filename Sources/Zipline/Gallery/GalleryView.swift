import SwiftUI
import ZiplineKit

/// Root of the Gallery tab. Deliberately thin: the tab bar is often re-evaluated (during an upload
/// on every progress step), and this way `GalleryScreen`'s state isn't recreated over and over.
struct GalleryView: View {
    let session: SessionManager
    let services: AppServices

    var body: some View {
        GalleryScreen(session: session, services: services)
    }
}
