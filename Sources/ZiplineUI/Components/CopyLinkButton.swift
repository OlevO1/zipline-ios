import SwiftUI
import UIKit

/// Puts the link on the clipboard and asks the nearest `.toast(_:)` for a "Link copied" toast.
public struct CopyLinkButton: View {
    private let url: URL
    private let label: String

    @Environment(ToastCenter.self) private var toasts: ToastCenter?
    @State private var copyCount = 0

    public init(_ url: URL, label: String = "Copy Link") {
        self.url = url
        self.label = label
    }

    public var body: some View {
        let hasToast = toasts != nil
        Button(label, systemImage: "link", action: copy)
            // If there's no toast nearby, the haptic still gives feedback (with a toast, the toast does it; no double).
            .sensoryFeedback(.success, trigger: copyCount) { _, _ in !hasToast }
    }

    private func copy() {
        UIPasteboard.general.url = url
        copyCount += 1
        toasts?.show("Link copied")
    }
}
