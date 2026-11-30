import SwiftUI
import UIKit

/// Motion and haptic tokens: every animation in the app picks from these few springs, there are no custom durations.
/// With Reduce Motion, movement is replaced by a fade (or an instant switch).
public enum Motion {
    /// Quick feedback: press, selection, toggles, error text, toast.
    public static let snappy = Animation.snappy(duration: 0.3)
    /// State and content changes: loading → content, grid and list items, steps.
    public static let smooth = Animation.smooth(duration: 0.35)
    /// Rare, delightful appearance (toast): a barely noticeable bounce.
    public static let bouncy = Animation.bouncy(duration: 0.35, extraBounce: -0.15)
    /// Reduce Motion: fade only.
    public static let fade = Animation.easeInOut(duration: 0.2)

    /// `withAnimation` for places without `@Environment` (models, button actions).
    @MainActor
    public static func animate<Result>(_ animation: Animation = smooth, _ body: () throws -> Result) rethrows -> Result {
        try withAnimation(UIAccessibility.isReduceMotionEnabled ? fade : animation, body)
    }
}

public extension SensoryFeedback {
    /// Committing a swipe action.
    static var commit: SensoryFeedback { .impact(weight: .medium) }
    /// The refresh has finished.
    static var settle: SensoryFeedback { .impact(flexibility: .soft) }
}

public extension View {
    /// `animation(_:value:)` with a Motion token. With Reduce Motion: `reduced` (a fade by default; nil = instant).
    func motion<V: Equatable>(_ animation: Animation, value: V, reduced: Animation? = Motion.fade) -> some View {
        modifier(MotionModifier(animation: animation, reduced: reduced, value: value))
    }

    /// Error haptic when a new error appears.
    func errorFeedback<V: Equatable>(_ error: V?) -> some View {
        sensoryFeedback(.error, trigger: error) { _, new in new != nil }
    }

    /// `refreshable` with a haptic: a soft impact at the end (the system itself gives one on pull-down).
    func refreshableWithHaptics(action: @escaping @Sendable () async -> Void) -> some View {
        modifier(RefreshHaptics(action: action))
    }

    /// A grid cell is the source of the viewer's zoom transition (if there is a namespace).
    @ViewBuilder func zoomSource(id: some Hashable, in namespace: Namespace.ID?) -> some View {
        if let namespace {
            matchedTransitionSource(id: id, in: namespace)
        } else {
            self
        }
    }

    /// The opened view zooms from the source cell. With Reduce Motion the system's default presentation stays.
    func zoomTransition(sourceID: some Hashable, in namespace: Namespace.ID?) -> some View {
        modifier(ZoomTransition(sourceID: sourceID, namespace: namespace))
    }
}

/// Press feedback for tappable cards and cells: slight shrink, dimming with Reduce Motion.
/// Not needed on a plain `List` row: the system highlights those.
public struct PressableButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        PressableLabel(configuration: configuration)
    }
}

public extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
}

private struct PressableLabel: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let pressed = configuration.isPressed
        configuration.label
            .scaleEffect(pressed && !reduceMotion ? 0.97 : 1)
            .opacity(pressed && reduceMotion ? 0.7 : 1)
            .animation(reduceMotion ? Motion.fade : Motion.snappy, value: pressed)
    }
}

private struct MotionModifier<V: Equatable>: ViewModifier {
    let animation: Animation
    let reduced: Animation?
    let value: V
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? reduced : animation, value: value)
    }
}

private struct RefreshHaptics: ViewModifier {
    let action: @Sendable () async -> Void
    @State private var finished = 0

    func body(content: Content) -> some View {
        content
            .refreshable { @MainActor in
                await action()
                finished += 1
            }
            .sensoryFeedback(.settle, trigger: finished)
    }
}

private struct ZoomTransition<ID: Hashable>: ViewModifier {
    let sourceID: ID
    let namespace: Namespace.ID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if let namespace, !reduceMotion {
            content.navigationTransition(.zoom(sourceID: sourceID, in: namespace))
        } else {
            content
        }
    }
}
