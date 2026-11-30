import os
import ZiplineKit

public extension Logger {
    /// Log of user actions and errors handled in the UI.
    /// Never holds tokens, passwords or TOTP codes; usernames and file names only with `privacy: .private`.
    static let ui = Logger(subsystem: "xyz.olevo.zipline", category: "ui")
}

public extension ZiplineError {
    /// An error meant for the error banner: logs it with the caller's location, swallows cancellation (a vanished view's `.task`).
    func logged(file: String = #fileID, function: String = #function) -> ZiplineError? {
        guard self != .cancelled else { return nil }
        // The case name and the HTTP/Zipline code are public; the text detail (file name, server message) is private only.
        let kind = Mirror(reflecting: self).children.first?.label ?? String(describing: self)
        var codes = ""
        if case .api(let status, let code, _) = self { codes = " \(status)/\(code.map(String.init) ?? "-")" }
        let detail = String(describing: self)
        Logger.ui.error("\(file, privacy: .public) \(function, privacy: .public): \(kind, privacy: .public)\(codes, privacy: .public) \(detail, privacy: .private)")
        return self
    }
}
