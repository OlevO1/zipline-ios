import PhotosUI
import SwiftUI
import ZiplineUI

extension View {
    /// The upload pickers and sheet. Must be applied to the screen content (not the toolbar button),
    /// so that redrawing the toolbar doesn't dismiss them.
    func uploadPresentations(_ flow: UploadFlowModel, services: AppServices) -> some View {
        modifier(UploadPresentations(flow: flow, services: services))
    }
}

private struct UploadPresentations: ViewModifier {
    @Bindable var flow: UploadFlowModel
    let services: AppServices

    func body(content: Content) -> some View {
        content
            .photosPicker(
                isPresented: $flow.showsPhotos,
                selection: $flow.photoItems,
                maxSelectionCount: 50,
                matching: .any(of: [.images, .videos]),
                preferredItemEncoding: flow.compatibleImages ? .compatible : .current
            )
            .fileImporter(
                isPresented: $flow.showsFiles,
                allowedContentTypes: [.item],
                allowsMultipleSelection: true,
                onCompletion: flow.filesImported
            )
            .sheet(item: $flow.staged, onDismiss: flow.sheetDismissed) { staged in
                UploadSheet(staged: staged, services: services, didEnqueue: flow.enqueued)
            }
            .errorAlert($flow.errorMessage)
            .onChange(of: flow.photoItems) { flow.photosChanged() }
    }
}
