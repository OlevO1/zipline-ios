import Observation

/// Put into the environment by the `.toast(_:)` modifier, so deeper views
/// (e.g. `CopyLinkButton`) can request a toast at the top of the screen too.
@MainActor @Observable public final class ToastCenter {
    public var message: String?

    public init() {}

    public func show(_ message: String) {
        self.message = message
    }
}
