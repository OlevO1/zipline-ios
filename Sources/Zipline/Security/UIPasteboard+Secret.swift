import UIKit
import UniformTypeIdentifiers

extension UIPasteboard {
    /// A secret (API token, TOTP key) stays on this device (no Universal Clipboard) and is removed after 60 seconds.
    func copySecret(_ value: String) {
        setItems([[UTType.plainText.identifier: value]],
                 options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(60)])
    }
}
