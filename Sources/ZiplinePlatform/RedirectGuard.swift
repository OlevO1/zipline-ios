import Foundation
import os

/// Stops any redirect that leaves the original scheme, host or port.
///
/// URLSession copies the original headers, `Authorization` included, onto the redirected request, and a 307/308 also
/// re-sends the body (password, upload chunk). Zipline's API never redirects, but a proxy in front of it can (an auth
/// gateway on another host, an https → http downgrade), which would hand the long-lived token to someone else.
/// A blocked redirect comes back to the caller as the 3xx response itself, so it surfaces as a server error.
public final class RedirectGuard: NSObject, URLSessionTaskDelegate, Sendable {
    public static let shared = RedirectGuard()

    /// Ephemeral, cookie- and cache-free session with the guard: for every authenticated request.
    public static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        // No cache: responses carry the token (`/api/user/token`) or private file bodies.
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration, delegate: shared, delegateQueue: nil)
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                           newRequest request: URLRequest) async -> URLRequest? {
        let original = task.originalRequest?.url
        guard let target = request.url, Self.sameOrigin(original, target) else {
            Logger.network.error("redirect to another origin blocked: \(original?.host() ?? "", privacy: .public) → \(request.url?.host() ?? "", privacy: .public)")
            return nil
        }
        return request
    }

    static func sameOrigin(_ a: URL?, _ b: URL) -> Bool {
        guard let a else { return false }
        return a.scheme?.lowercased() == b.scheme?.lowercased()
            && a.host()?.lowercased() == b.host()?.lowercased()
            && (a.port ?? defaultPort(a)) == (b.port ?? defaultPort(b))
    }

    private static func defaultPort(_ url: URL) -> Int {
        url.scheme?.lowercased() == "http" ? 80 : 443
    }
}
