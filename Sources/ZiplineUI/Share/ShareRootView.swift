import SwiftUI
import ZiplineKit
import ZiplinePlatform

/// Root view of the share extension. Signed in, it shows the confirmation window; signed out,
/// depending on the `CredentialStore` mode, a message, or (with its own store) the sign-in flow.
/// The caller (`ShareViewController`) has already restored the stored sign-in.
public struct ShareRootView: View {
    private let payload: SharedPayload
    private let session: SessionManager
    private let onFinish: () -> Void
    private let onCancel: () -> Void

    public init(payload: SharedPayload, session: SessionManager, onFinish: @escaping () -> Void, onCancel: @escaping () -> Void) {
        self.payload = payload
        self.session = session
        self.onFinish = onFinish
        self.onCancel = onCancel
    }

    public var body: some View {
        ZStack {
            if let client = session.client, let credentials = session.credentials {
                ShareFlowView(
                    payload: payload,
                    session: session,
                    client: client,
                    credentials: credentials,
                    onFinish: onFinish,
                    onCancel: onCancel
                )
            } else if CredentialStore.shared.mode == .local {
                // Own store: the extension signs in itself, and confirmation follows on success.
                VStack(spacing: 0) {
                    HStack {
                        Button("Cancel", action: onCancel)
                        Spacer()
                    }
                    .padding(Theme.spacing)
                    LoginFlowView(session: session)
                }
                .background(Theme.groupedBackground)
            } else {
                ShareSignedOutView(cancel: onCancel)
            }
        }
        .motion(Motion.smooth, value: session.credentials != nil)
        .sensoryFeedback(.success, trigger: session.credentials != nil) { old, new in !old && new }
        .environment(session)
        .appStyle()
    }
}

/// Shared store and not signed in: you have to sign in in the app.
private struct ShareSignedOutView: View {
    let cancel: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Not Signed In", systemImage: "person.crop.circle.badge.exclamationmark")
        } description: {
            Text("Sign in to the Zipline app, then share again.")
        } actions: {
            Button("Cancel", action: cancel)
                .buttonStyle(.bordered)
        }
    }
}
