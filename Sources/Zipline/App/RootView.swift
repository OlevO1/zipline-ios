import SwiftUI
import ZiplineKit
import ZiplineUI

/// The tabs when signed in, otherwise the sign-in flow.
struct RootView: View {
    @Environment(SessionManager.self) private var session
    @State private var didRestore = false

    private var isSignedIn: Bool { session.client != nil && session.credentials != nil }
    /// 0: launch, 1: sign-in, 2: tabs (for the crossfade between them).
    private var screen: Int { isSignedIn ? 2 : didRestore ? 1 : 0 }

    var body: some View {
        ZStack {
            if let client = session.client, session.credentials != nil {
                MainTabView(session: session, client: client)
            } else if didRestore {
                LoginFlowView(session: session)
            } else {
                // At launch, while the Keychain read is in progress: don't flash the login screen.
                Color(uiColor: .systemBackground).ignoresSafeArea()
            }
        }
        .motion(Motion.smooth, value: screen)
        .sensoryFeedback(.success, trigger: isSignedIn) { old, new in !old && new && didRestore }
        .task {
            await session.restore()
            didRestore = true
        }
        .onChange(of: session.credentials == nil) { _, signedOut in
            if signedOut { FileDownloader.removeAll() }
        }
    }
}
