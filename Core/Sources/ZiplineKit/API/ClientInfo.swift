import Foundation

/// Client identification on every request (`x-zipline-client`, `User-Agent`).
public struct ClientInfo: Sendable, Equatable {
    public var device: String
    public var appVersion: String

    public init(device: String, appVersion: String) {
        self.device = device
        self.appVersion = appVersion
    }

    /// `{"client":"Zipline iOS","device":…,"ua":"ZiplineiOS/<v>"}`
    public var headerValue: String {
        let fields = ["client": "Zipline iOS", "device": device, "ua": userAgent]
        let data = (try? ZiplineJSON.encoder.encode(fields)) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    public var userAgent: String { "ZiplineiOS/\(appVersion)" }
}
