import Foundation

/// Upload expiry (`x-zipline-deletes-at`).
public enum Expiry: Codable, Sendable, Hashable {
    case serverDefault, never, after(String), at(Date)       // after: ms format ("7d")

    private static let presets = ["1h", "1d", "7d", "30d", "90d", "365d"]

    /// `.serverDefault` → nil (no header), `.at` → `"date=<ISO>"`.
    public var headerValue: String? {
        switch self {
        case .serverDefault: nil
        case .never: "never"
        case .after(let duration): duration
        case .at(let date): "date=" + ZiplineJSON.formatDate(date)
        }
    }

    public var title: String {
        switch self {
        case .serverDefault: return "Server Default"
        case .never: return "Never"
        case .at(let date): return date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Locale(identifier: "en_US")))
        case .after(let duration):
            guard let match = duration.wholeMatch(of: /(\d+) *([a-zA-Z]+)/), let count = Int(match.1) else { return duration }
            switch (count, match.2.lowercased()) {
            case (7, "d"): return 1.counted("week")
            case (365, "d"): return 1.counted("year")
            case (_, "s"): return count.counted("second")
            case (_, "m"): return count.counted("minute")
            case (_, "h"): return count.counted("hour")
            case (_, "d"): return count.counted("day")
            case (_, "w"): return count.counted("week")
            case (_, "y"): return count.counted("year")
            default: return duration
            }
        }
    }

    /// The offered expiry choices. If the server has a limit, "Never" and options above the limit are left out.
    public static func choices(maxExpiration: String?) -> [Expiry] {
        guard let maxExpiration else { return [.serverDefault] + presets.map(Expiry.after) + [.never] }
        guard let limit = MSDuration.parse(maxExpiration) else { return [.serverDefault] + presets.map(Expiry.after) }
        var result = [Expiry.serverDefault] + presets.filter { MSDuration.parse($0)! <= limit }.map(Expiry.after)
        // clamped() returns the limit, so the limit must be selectable
        if !presets.contains(where: { MSDuration.parse($0) == limit }) { result.append(.after(maxExpiration)) }
        return result
    }

    /// Replaces an expiry above the limit (or "Never") with the limit; unchanged without a limit.
    /// The server would reject a date that has already passed (e.g. an old saved default) with 1001: switch to the server default.
    public func clamped(maxExpiration: String?) -> Expiry {
        if case .at(let date) = self, date.timeIntervalSinceNow <= 0 { return .serverDefault }
        guard let maxExpiration, let limit = MSDuration.parse(maxExpiration) else { return self }
        switch self {
        case .serverDefault: return self
        case .never: return .after(maxExpiration)
        case .after(let duration): return (MSDuration.parse(duration) ?? .infinity) > limit ? .after(maxExpiration) : self
        case .at(let date): return date.timeIntervalSinceNow > limit ? .after(maxExpiration) : self
        }
    }
}
