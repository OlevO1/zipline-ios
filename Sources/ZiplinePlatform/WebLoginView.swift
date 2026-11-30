import os
import SwiftUI
import WebKit
import ZiplineKit

/// OAuth sign-in in an embedded browser: opens `startURL`, and when the server redirects to
/// `/dashboard` after a successful callback, hands over the value of the `zipline_session` cookie.
///
/// The data store is non-persistent: nothing remains of it after the sheet closes. The cookie value is never logged.
public struct WebLoginView: UIViewRepresentable {
    private let startURL: URL
    private let server: URL
    private let onSessionCookie: (String) -> Void
    private let onError: (String) -> Void

    public init(startURL: URL, server: URL, onSessionCookie: @escaping (String) -> Void, onError: @escaping (String) -> Void) {
        self.startURL = startURL
        self.server = server
        self.onSessionCookie = onSessionCookie
        self.onError = onError
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(server: server, onSessionCookie: onSessionCookie, onError: onError)
    }

    public func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        Logger.auth.info("OAuth: opened \(startURL.path, privacy: .public)")
        webView.load(URLRequest(url: startURL))
        return webView
    }

    public func updateUIView(_ webView: WKWebView, context: Context) {}

    @MainActor public final class Coordinator: NSObject, WKNavigationDelegate {
        private let server: URL
        private let onSessionCookie: (String) -> Void
        private let onError: (String) -> Void
        /// After the first result every further navigation is blocked, and there are no more callbacks.
        private var isFinished = false

        init(server: URL, onSessionCookie: @escaping (String) -> Void, onError: @escaping (String) -> Void) {
            self.server = server
            self.onSessionCookie = onSessionCookie
            self.onError = onError
        }

        public func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard !isFinished else { return .cancel }
            guard navigationAction.targetFrame?.isMainFrame != false, let url = navigationAction.request.url else { return .allow }
            return await finish(ifDone: url, in: webView) ? .cancel : .allow
        }

        public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard !isFinished, let url = webView.url else { return }
            Task {
                if await finish(ifDone: url, in: webView) { return }
                await reportCallbackError(url, in: webView)
            }
        }

        public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
            report(error)
        }

        public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
            report(error)
        }

        /// True if the sign-in ended with this URL (success or the server's error page).
        private func finish(ifDone url: URL, in webView: WKWebView) async -> Bool {
            guard url.host == server.host else { return false }
            if url.path.hasPrefix("/dashboard") {
                let cookies = await webView.configuration.websiteDataStore.httpCookieStore.allCookies()
                guard !isFinished, let cookie = cookies.last(where: isSessionCookie) else { return isFinished }
                isFinished = true
                Logger.auth.info("OAuth: got the session cookie")
                onSessionCookie(cookie.value)
                return true
            }
            if url.path.hasPrefix("/auth/login"),
               let error = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "error" })?.value {
                isFinished = true
                Logger.auth.error("OAuth: the server redirected to an error page")
                onError(error)
                return true
            }
            return false
        }

        private func isSessionCookie(_ cookie: HTTPCookie) -> Bool {
            guard cookie.name == "zipline_session", !cookie.value.isEmpty, let host = server.host else { return false }
            // Host-only: a cookie planted on a parent domain could sign the app into someone else's account.
            return cookie.domain.lowercased() == host.lowercased()
        }

        /// Zipline reports a callback error as JSON (e.g. 3016), not with a redirect.
        private func reportCallbackError(_ url: URL, in webView: WKWebView) async {
            guard url.host == server.host, url.path.hasPrefix("/api/auth/oauth") else { return }
            struct Body: Decodable { let error: String?; let code: Int?; let statusCode: Int? }
            guard let text = try? await webView.evaluateJavaScript("document.body.innerText") as? String,
                  let body = try? JSONDecoder().decode(Body.self, from: Data(text.utf8)), body.error != nil, !isFinished else { return }
            isFinished = true
            Logger.auth.error("OAuth: callback error \(body.code ?? 0)")
            onError(ZiplineError.api(status: body.statusCode ?? 400, code: body.code, message: body.error ?? "").userMessage)
        }

        private func report(_ error: any Error) {
            let error = error as NSError
            // Our own .cancel decision also arrives as an error (NSURLErrorCancelled, WebKit 102): that is not an error.
            let isOwnCancel = error.code == NSURLErrorCancelled || (error.domain == "WebKitErrorDomain" && error.code == 102)
            guard !isFinished, !isOwnCancel else { return }
            isFinished = true
            Logger.auth.error("OAuth: load error \(error.domain, privacy: .public) \(error.code)")
            onError(ZiplineError.network(error.localizedDescription).userMessage)
        }
    }
}
