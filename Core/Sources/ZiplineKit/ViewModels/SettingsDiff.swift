import Foundation

/// Compares and groups the flat keys of the server settings.
public enum SettingsDiff {
    /// For keys with a `null` value JSON doesn't reveal the type. In the v4.8.4 schema
    /// (`server/settings/index.ts`) this is the only nullable number; other null keys are text (or JSON text).
    public static let nullableNumberKeys: Set<String> = ["ratelimitWindow"]

    /// The changed (or new) top-level keys with their new values.
    /// Keys with object or array values are sent whole, because the server replaces per key.
    public static func changes(original: JSONValue, edited: JSONValue) -> [String: JSONValue] {
        guard case .object(let old) = original, case .object(let new) = edited else { return [:] }
        return new.filter { old[$0.key] != $0.value }
    }

    /// `coreReturnHttpsUrls` → (`core`, `ReturnHttpsUrls`): the prefix runs up to the first capital letter.
    /// For a key without capitals both are the whole key.
    public static func split(key: String) -> (section: String, name: String) {
        guard let cut = key.firstIndex(where: \.isUppercase), cut != key.startIndex else { return (key, key) }
        return (String(key[..<cut]), String(key[cut...]))
    }
}
