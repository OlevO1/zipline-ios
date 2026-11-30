import Foundation

/// Duration parsing matching the server's `ms` npm package, short units only.
public enum MSDuration {
    private static let seconds: [String: Double] = [
        "ms": 0.001, "s": 1, "m": 60, "h": 3600, "d": 86_400, "w": 604_800, "y": 31_557_600,
    ]

    /// `"30d"` → 2 592 000 seconds. Without a unit it is milliseconds (like `ms`).
    public static func parse(_ string: String) -> TimeInterval? {
        guard let match = string.wholeMatch(of: /(-?\d*\.?\d+) *(ms|s|m|h|d|w|y)?/.ignoresCase()),
              let value = Double(match.1) else { return nil }
        return value * seconds[match.2?.lowercased() ?? "ms"]!
    }
}
