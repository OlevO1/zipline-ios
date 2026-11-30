import Foundation

/// Size parsing matching the server's `bytes` npm package (base 1024), and formatting for display.
public enum ByteSize {
    private static let units: [String: Double] = [
        "b": 1, "kb": 1024, "mb": 1_048_576, "gb": 1_073_741_824,
        "tb": 1_099_511_627_776, "pb": 1_125_899_906_842_624,
    ]

    /// `"25mb"` → 26 214 400. Without a unit (or with an unknown one) it takes the leading integer, like `parseInt`.
    public static func parse(_ string: String) -> Int64? {
        if let match = string.wholeMatch(of: /([+-]?\d+(?:\.\d+)?) *(kb|mb|gb|tb|pb)/.ignoresCase()),
           let value = Double(match.1), let unit = units[match.2.lowercased()] {
            return Int64((value * unit).rounded(.down))
        }
        // parseInt: leading whitespace, sign, then digits; the rest is discarded
        guard let match = string.prefixMatch(of: /\s*([+-]?\d+)/) else { return nil }
        return Int64(match.1)
    }

    /// `1_288_490` → `"1.2 MB"`, `999` → `"999 B"`.
    public static func format(_ bytes: Int64) -> String {
        let names = ["B", "KB", "MB", "GB", "TB", "PB"]
        var value = Double(bytes)
        var index = 0
        // the rounded value decides, so 1023.99 KB → "1 MB", not "1024 KB"
        while index < names.count - 1, (abs(value) * 10).rounded() / 10 >= 1024 {
            value /= 1024
            index += 1
        }
        if index == 0 { return "\(bytes) B" }
        let tenths = Int64((value * 10).rounded())
        let fraction = abs(tenths % 10)
        return fraction == 0 ? "\(tenths / 10) \(names[index])" : "\(tenths / 10).\(fraction) \(names[index])"
    }
}
