public extension Int {
    /// English count phrase: `1.counted("file")` → "1 file", `3.counted("file")` → "3 files".
    func counted(_ singular: String, _ plural: String? = nil) -> String {
        "\(self) \(self == 1 ? singular : plural ?? singular + "s")"
    }
}
