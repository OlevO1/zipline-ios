import Foundation
import ZiplineKit

/// Writes fixtures from the responses of `LiveServerTests` (`ZIPLINE_IT_RECORD=1`). Anonymizes: IDs and secrets become
/// deterministic `REDACTED-<n>`, file, folder, tag and user names and links become neutral values
/// (live server rule: the user's real data must never get into the repo).
final class Recorder: @unchecked Sendable {
    // @unchecked: the lock protects all state.
    private let lock = NSLock()
    private var captured: [String: JSONValue] = [:]

    /// (method, path) → fixture name; the first match counts.
    private func fixtureName(_ request: HTTPRequest) -> String? {
        let path = request.path
        switch (request.method, path) {
        case (.get, "/api/server/public"): return "server-public"
        case (.get, "/api/server/settings/web"): return "settings-web"
        case (.get, "/api/version"): return "version"
        case (.get, "/api/user/files"): return "files-page"
        case (.get, "/api/user/folders"): return "folders"
        case (.get, "/api/user/stats"): return "user-stats"
        case (.get, "/api/user/activity"): return "activity"
        case (.get, "/api/user/sessions"): return "sessions"
        case (.get, "/api/user"): return "user"
        case (.get, "/api/user/export"): return "export"
        case (.get, "/api/user/mfa/passkey"): return "passkeys"
        case (.get, "/api/auth/invites"): return "invite"
        // First the first element of the list (it has a `files` array); if empty, the test's own tag.
        case (.get, "/api/user/tags"), (.post, "/api/user/tags"): return "tag"
        case (.post, "/api/user/urls"): return "short-url"
        case (.get, _) where path.hasPrefix("/api/user/folders/"): return "folder"
        case (.get, _) where path.hasPrefix("/api/user/files/") && !path.hasSuffix("/raw"): return "file"
        default: return nil
        }
    }

    func record(_ request: HTTPRequest, _ response: HTTPResponse) {
        guard (200..<300).contains(response.status), let name = fixtureName(request),
              var value = try? ZiplineJSON.decoder.decode(JSONValue.self, from: response.body) else { return }
        let firstOfList = name == "invite" || (name == "tag" && request.method == .get)
        switch name {
        case _ where firstOfList:
            // The first element of the list (the fixture is a single element); an empty list isn't recorded.
            guard case .array(let items) = value, let first = items.first else { return }
            value = first
        case "export", "passkeys":
            guard case .array(let items) = value, !items.isEmpty else { return }
        case "settings-web":
            // Only the routes are needed from the web config (the rest is the settings of the user's server).
            value = .object(["config": .object(["files": .object(["route": value["config"]?["files"]?["route"] ?? .string("/u")]),
                                                "urls": .object(["route": value["config"]?["urls"]?["route"] ?? .string("/go")])]),
                             "codeMap": .array([])])
        default: break
        }
        lock.withLock { if captured[name] == nil { captured[name] = value } }
    }

    func writeFixtures() throws {
        let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("ZiplineKitTests/Fixtures")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        var anonymizer = Anonymizer()
        for (name, value) in lock.withLock({ captured }).sorted(by: { $0.key < $1.key }) {
            let data = try encoder.encode(anonymizer.clean(value, key: nil))
            try (data + Data("\n".utf8)).write(to: directory.appendingPathComponent("\(name).json"))
        }
    }
}

/// Replacement by key; the same original value always maps to the same replacement (so ID references stay consistent).
struct Anonymizer {
    private var mapping: [String: String] = [:]
    private var counters: [String: Int] = [:]

    private static let idKeys: Set = ["id", "userId", "folderId", "inviterId", "parentId", "fileId", "sessionId", "code"]
    private static let secretKeys: Set = ["token", "partialToken", "secret", "qrcode", "totpSecret"]
    /// `reg` is the passkey's WebAuthn registration (credential ID, attestation): it comes in the user object.
    private static let nulledKeys: Set = ["avatar", "discordComponentEmbed", "loginBackground", "embed", "reg"]

    private mutating func stable(_ original: String, kind: String, make: (Int) -> String) -> String {
        let key = "\(kind):\(original)"
        if let known = mapping[key] { return known }
        counters[kind, default: 0] += 1
        let value = make(counters[kind]!)
        mapping[key] = value
        return value
    }

    private mutating func fileName(_ original: String) -> String {
        let ext = (original as NSString).pathExtension
        return stable(original, kind: "file") { ext.isEmpty ? "file-\($0)" : "file-\($0).\(ext)" }
    }

    mutating func clean(_ value: JSONValue, key: String?) -> JSONValue {
        if let key, Self.nulledKeys.contains(key) { return .null }
        switch value {
        case .object(let object):
            var result: [String: JSONValue] = [:]
            // Sorted order: so the numbering (file-1, REDACTED-1…) is the same from run to run.
            for (childKey, child) in object.sorted(by: { $0.key < $1.key }) { result[childKey] = clean(child, key: childKey) }
            return .object(result)
        case .array(let items):
            return .array(items.map { clean($0, key: key) })
        case .string(let string):
            return .string(cleanString(string, key: key))
        default:
            return value
        }
    }

    private mutating func cleanString(_ string: String, key: String?) -> String {
        guard let key else { return string }
        if Self.idKeys.contains(key) { return stable(string, kind: "id") { "REDACTED-\($0)" } }
        if Self.secretKeys.contains(key) { return "REDACTED" }
        switch key {
        case "name", "originalName": return fileName(string)
        case "url":
            // "/i/<name>" or "https://<host>/go/<vanity>": host and name are replaced, the route stays.
            let components = URLComponents(string: string)
            let path = components?.path ?? string
            let last = path.split(separator: "/").last.map(String.init) ?? path
            let route = String(path.dropLast(last.count))
            let origin = components?.scheme.map { "\($0)://i.example.com" } ?? ""
            return "\(origin)\(route)\(fileName(last))"
        case "destination": return stable(string, kind: "destination") { "https://example.com/link-\($0)" }
        case "vanity": return stable(string, kind: "vanity") { "link-\($0)" }
        case "username": return "user"
        case "ua": return "Mozilla/5.0"
        case "device": return "device"
        case "title": return "Zipline"
        case "tos": return "# Terms"
        case "path": return string.hasPrefix(".thumbnail") ? ".thumbnail.REDACTED.jpg" : "REDACTED"
        case "domains": return stable(string, kind: "domain") { "d\($0).example.com" }
        default: return string
        }
    }
}
