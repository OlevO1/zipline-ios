import Foundation
import ZiplineKit

/// Contents of `Fixtures/<name>.json` (real v4.8.4 responses, recorded by the live tests).
func fixture(_ name: String) throws -> String {
    guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures") else {
        throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "Fixtures/\(name).json"])
    }
    return try String(contentsOf: url, encoding: .utf8)
}

/// The fixture as JSON: tests compute expected values from it, so they stay green after re-recording.
func fixtureJSON(_ name: String) throws -> JSONValue {
    try ZiplineJSON.decoder.decode(JSONValue.self, from: Data(try fixture(name).utf8))
}

extension JSONValue {
    var stringValue: String? { if case .string(let value) = self { value } else { nil } }
    var boolValue: Bool? { if case .bool(let value) = self { value } else { nil } }
    var intValue: Int? { if case .number(let value) = self { Int(value) } else { nil } }
    var int64Value: Int64? { if case .number(let value) = self { Int64(value) } else { nil } }
    var arrayValue: [JSONValue] { if case .array(let value) = self { value } else { [] } }
}
