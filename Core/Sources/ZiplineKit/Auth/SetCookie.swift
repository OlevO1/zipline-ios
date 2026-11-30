import Foundation

/// The transport doesn't store cookies: sign-in reads what it needs from `Set-Cookie` itself.
public enum SetCookie {
    /// The value of the cookie called `name`, or `nil` if there is none (or the server is deleting it: empty value).
    ///
    /// The transport joins multiple `Set-Cookie` lines with `"\n"`; Darwin's comma-joined form is
    /// accepted too. `url` is part of the contract: we don't check the Domain attribute, because the response
    /// came from the server itself.
    public static func value(named name: String, in response: HTTPResponse, url: URL) -> String? {
        guard let header = response.headers.first(where: { $0.key.lowercased() == "set-cookie" })?.value else { return nil }
        var found: String?
        for cookie in header.split(whereSeparator: { $0 == "\n" || $0 == "," }) {
            // Only the pair before the first `;` is the cookie; the rest are attributes (Path, Max-Age, …).
            let pair = cookie.prefix { $0 != ";" }.trimmingCharacters(in: .whitespaces)
            guard let equals = pair.firstIndex(of: "="), pair[..<equals] == name else { continue }
            let value = pair[pair.index(after: equals)...]
            if !value.isEmpty { found = String(value) }
        }
        return found
    }
}
