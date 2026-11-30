import Foundation

/// Relative date text: "Today 14:20", "Yesterday 09:05", "3 days ago", otherwise an absolute date.
/// Works for future dates (expiry) too: "Today 15:30", "Tomorrow 08:00", "in 3 days".
public enum DateText {
    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    public static func relative(_ date: Date, now: Date, calendar: Calendar) -> String {
        // Difference in calendar days, not elapsed hours: 23:50 → 00:10 is already "Yesterday".
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: now),
            to: calendar.startOfDay(for: date)
        ).day ?? 0

        switch days {
        case 0: return "Today \(time(date, calendar))"
        case -1: return "Yesterday \(time(date, calendar))"
        case 1: return "Tomorrow \(time(date, calendar))"
        case -6 ... -2: return "\((-days).counted("day")) ago"
        case 2...6: return "in \(days.counted("day"))"
        default:
            let parts = calendar.dateComponents([.year, .month, .day], from: date)
            return "\(months[(parts.month ?? 1) - 1]) \(parts.day ?? 0), \(parts.year ?? 0)"
        }
    }

    private static func time(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return "\(padded(parts.hour)):\(padded(parts.minute))"
    }

    private static func padded(_ value: Int?) -> String {
        let value = value ?? 0
        return value < 10 ? "0\(value)" : "\(value)"
    }
}
