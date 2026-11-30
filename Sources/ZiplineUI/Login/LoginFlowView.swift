import SwiftUI
import ZiplineKit

/// The whole sign-in flow. Used by both the app and the share extension.
/// On success `session.signIn` runs; the caller switches views when `session.credentials` changes.
public struct LoginFlowView: View {
    @State private var model: LoginFlowModel

    public init(session: SessionManager) {
        _model = State(initialValue: LoginFlowModel(session: session))
    }

    public var body: some View {
        NavigationStack(path: $model.path) {
            ServerStepView(model: model)
                .navigationDestination(for: LoginStep.self) { step in
                    switch step {
                    case .credentials: CredentialsStepView(model: model)
                    case .totp: TOTPStepView(model: model)
                    case .browserGuide(let google): PasskeyBrowserGuideView(model: model, google: google)
                    case .token: TokenPasteView(model: model)
                    case .register: RegisterView(model: model)
                    }
                }
        }
        .onChange(of: model.path) { model.pathChanged() }
    }
}
