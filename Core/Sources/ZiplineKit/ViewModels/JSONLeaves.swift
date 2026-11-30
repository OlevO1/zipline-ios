import Foundation

/// Unpacks server statistics (`JSONValue`) for a key–value list and a time series chart.
public enum JSONLeaves {
    public struct Leaf: Sendable, Equatable, Identifiable {
        public let key: String
        public let value: Double
        public var id: String { key }
        public var title: String { JSONLeaves.title(forKey: key) }
        public var isByteCount: Bool { JSONLeaves.isByteCount(key: key) }
    }

    public struct Point: Sendable, Equatable, Identifiable {
        public let date: Date
        public let values: [String: Double]
        public var id: Date { date }
    }

    /// Display name of a JSON path: "latest.data.fileViews" → "File Views", "storage.used" → "Storage Used".
    public static func title(forKey key: String) -> String {
        let parts = key.split(separator: ".").map(String.init)
        let name = parts.last ?? key
        if parts.dropLast().last == "storage" { return "Storage " + words(name) }
        let named = ["storage": "Storage Used", "urls": "Links", "urlViews": "Link Views"]
        return named[name] ?? words(name)
    }

    /// Whether the value under this path is a size in bytes.
    public static func isByteCount(key: String) -> Bool {
        let parts = key.lowercased().split(separator: ".")
        guard let name = parts.last else { return false }
        return parts.dropLast().last == "storage" || ["storage", "size", "bytes"].contains { name.contains($0) }
    }

    /// "fileViews" → "File Views".
    private static func words(_ camelCase: String) -> String {
        var result = ""
        for character in camelCase {
            if character.isUppercase, !result.isEmpty { result.append(" ") }
            result.append(result.isEmpty ? Character(character.uppercased()) : character)
        }
        return result
    }

    /// Numeric leaves by JSON path (`latest.data.files`), in alphabetical order. Arrays are skipped.
    public static func numbers(in value: JSONValue, path: String = "") -> [Leaf] {
        switch value {
        case .number(let number):
            return [Leaf(key: path, value: number)]
        case .object(let fields):
            return fields.sorted { $0.key < $1.key }.flatMap { key, child in
                numbers(in: child, path: path.isEmpty ? key : "\(path).\(key)")
            }
        default:
            return []
        }
    }

    /// The first array (the root or a field of an object) whose elements are all objects containing a date and
    /// at least one number. Sorted by date ascending; empty if there is none.
    public static func series(in value: JSONValue) -> [Point] {
        switch value {
        case .array(let items):
            let points = items.compactMap(point)
            return points.isEmpty || points.count != items.count ? [] : points.sorted { $0.date < $1.date }
        case .object(let fields):
            for (_, child) in fields.sorted(by: { $0.key < $1.key }) {
                let found = series(in: child)
                if !found.isEmpty { return found }
            }
            return []
        default:
            return []
        }
    }

    private static func point(_ value: JSONValue) -> Point? {
        guard case .object(let fields) = value else { return nil }
        var date: Date?
        var values: [String: Double] = [:]
        for (key, child) in fields.sorted(by: { $0.key < $1.key }) {
            switch child {
            case .number(let number): values[key] = number
            case .string(let string): date = date ?? ZiplineJSON.parseDate(string)
            default: break
            }
        }
        guard let date, !values.isEmpty else { return nil }
        return Point(date: date, values: values)
    }
}
