import SwiftUI

public extension View {
    /// A solid capsule appearing at the top that disappears after 2 seconds (not glass).
    /// Descendants can also request a toast through the `ToastCenter` in the environment.
    /// Must be added separately in a sheet, since the sheet sits above the parent view.
    func toast(_ message: Binding<String?>) -> some View {
        modifier(ToastModifier(message: message))
    }
}

private struct ToastModifier: ViewModifier {
    @Binding var message: String?
    @State private var center = ToastCenter()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var current: String? { message ?? center.message }

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let current {
                    Text(current)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color(uiColor: .systemBackground))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color(uiColor: .label), in: .capsule)
                        .padding(.top, 8)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                        .accessibilityHidden(true)   // VoiceOver gets it as an announcement
                        .task(id: current) { await dismiss(current) }
                }
            }
            .motion(Motion.bouncy, value: current)
            .sensoryFeedback(.success, trigger: current) { _, new in new != nil }
            .environment(center)
    }

    private func dismiss(_ shown: String) async {
        AccessibilityNotification.Announcement(shown).post()
        try? await Task.sleep(for: .seconds(2))
        guard !Task.isCancelled else { return }
        message = nil
        center.message = nil
    }
}
