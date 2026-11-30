import Foundation

/// One day from the `series` array of `GET /api/user/activity` (start of the day, in server time).
public struct ActivityDay: Codable, Sendable, Hashable, Identifiable {
    public var date: Date
    public var uploads: Int
    public var logins: Int

    public var id: Date { date }
}
