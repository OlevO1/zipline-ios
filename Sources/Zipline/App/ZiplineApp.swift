import SwiftUI
import ZiplineKit
import ZiplinePlatform
import ZiplineUI

@main
struct ZiplineApp: App {
    @State private var session = SessionManager.live()

    init() {
        ImageLoader.configureCache()
        UploadStaging.removeStale()
        // SwiftUI tints its own views; this covers what UIKit presents (dialogs, pickers, the share sheet).
        UIWindow.appearance().tintColor = Theme.accentUIColor
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .appStyle()
        }
    }
}
