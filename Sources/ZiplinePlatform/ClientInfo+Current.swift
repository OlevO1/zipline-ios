import Foundation
import UIKit
import ZiplineKit

extension ClientInfo {
    /// The device ("iPhone") and the app version. In the extension the version comes from its own bundle,
    /// which always matches the app's thanks to ship.sh.
    @MainActor public static var current: ClientInfo {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
        return ClientInfo(device: UIDevice.current.model, appVersion: version)
    }
}
