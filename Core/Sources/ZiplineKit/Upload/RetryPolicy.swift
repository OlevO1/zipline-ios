import Foundation

/// Retrying upload requests: only on network errors, 5xx and 429, with exponential backoff (1, 2, 4 s).
public struct RetryPolicy: Sendable {
    public var maxRetries = 3
    public var baseDelay: Duration = .seconds(1)
    public var sleep: @Sendable (Duration) async throws -> Void

    public init(maxRetries: Int = 3, baseDelay: Duration = .seconds(1),
                sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.maxRetries = maxRetries
        self.baseDelay = baseDelay
        self.sleep = sleep
    }

    public static let `default` = RetryPolicy()

    /// Delay before retry number `attempt` (starting at 0).
    func delay(beforeRetry attempt: Int) -> Duration {
        baseDelay * (1 << attempt)
    }

    static func isRetryable(_ error: ZiplineError) -> Bool {
        switch error {
        case .network: true
        case .api(let status, _, _): status >= 500 || status == 429
        default: false
        }
    }
}
