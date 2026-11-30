import Foundation

/// The typed server address → `scheme://host[:port]` (Zipline v4 doesn't run under a sub-path).
public enum ServerURL {
    public static func normalize(_ input: String) throws(ZiplineError) -> URL {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { throw .invalidServerURL }
        let withScheme = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        guard let parsed = URLComponents(string: withScheme),
              let scheme = parsed.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = parsed.host?.lowercased(), isValidHost(host)
        else { throw .invalidServerURL }

        var components = URLComponents()
        components.scheme = scheme
        components.host = host
        components.port = parsed.port
        guard let url = components.url else { throw .invalidServerURL }
        return url
    }

    // shortcut: ASCII host names and IPv4/IPv6 only; IDN (non-ASCII domains) would need punycode.
    private static func isValidHost(_ host: String) -> Bool {
        if host.hasPrefix("[") { return host.hasSuffix("]") && host.count > 2 }
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-.")
        return !host.isEmpty && host.allSatisfy(allowed.contains) && !host.hasPrefix(".") && !host.hasPrefix("-")
    }
}
