import SwiftUI
import ZiplineKit
import ZiplinePlatform

/// The signed-in share flow: confirmation → upload → result.
struct ShareFlowView: View {
    let session: SessionManager
    let credentials: Credentials
    let onFinish: () -> Void
    let onCancel: () -> Void

    @State private var model: ShareFlowModel
    @State private var confirmsCancel = false
    @State private var toast: String?

    init(payload: SharedPayload, session: SessionManager, client: ZiplineClient, credentials: Credentials,
         onFinish: @escaping () -> Void, onCancel: @escaping () -> Void) {
        self.session = session
        self.credentials = credentials
        self.onFinish = onFinish
        self.onCancel = onCancel
        _model = State(initialValue: ShareFlowModel(payload: payload, client: client, config: session.serverConfig))
    }

    var body: some View {
        ZStack {
            switch model.phase {
            case .confirm:
                ShareConfirmView(
                    payload: model.payload,
                    credentials: credentials,
                    client: model.client,
                    config: session.serverConfig,
                    plan: $model.plan,
                    options: $model.options,
                    confirm: start,
                    cancel: onCancel
                )
            case .working:
                working
            case .done:
                ShareResultView(
                    shortLinks: model.shortLinks,
                    jobs: model.queue?.jobs ?? [],
                    copiedCount: model.copiedCount,
                    retryShortLink: { id in Task { await model.retry(shortLink: id) } },
                    retryJob: { id in Task { await model.retry(job: id) } },
                    finish: onFinish
                )
            }
        }
        .toast($toast)
        .interactiveDismissDisabled(model.phase == .working)
        .motion(Motion.smooth, value: model.phase)
        .sensoryFeedback(trigger: model.phase) { _, phase in
            guard phase == .done else { return nil }
            return hasFailures ? .error : .success
        }
        .onChange(of: session.serverConfig) { _, config in model.configChanged(config) }
    }

    private var working: some View {
        NavigationStack {
            ZStack {
                if let queue = model.queue {
                    UploadProgressList(queue: queue, showsActions: false)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("Upload")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Stop") { confirmsCancel = true }
                }
            }
            .confirmationDialog("Stop the upload?", isPresented: $confirmsCancel, titleVisibility: .visible) {
                Button("Stop Upload", role: .destructive, action: abort)
            }
            .sensoryFeedback(.warning, trigger: confirmsCancel) { _, new in new }
        }
    }

    private var hasFailures: Bool {
        model.shortLinks.contains { $0.errorMessage != nil }
            || model.queue.map { UploadSummary(jobs: $0.jobs).failed > 0 } == true
    }

    private func start() {
        Task { await model.start() }
    }

    /// Cancel during upload: running items stop. The staged temporary copies are deleted
    /// by the caller (ShareViewController) on close, both on success and on Cancel.
    private func abort() {
        model.cancelAll()
        onCancel()
    }
}
