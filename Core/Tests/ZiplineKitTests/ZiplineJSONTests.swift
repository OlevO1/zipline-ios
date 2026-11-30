import Foundation
import XCTest
import ZiplineKit

final class ZiplineJSONTests: XCTestCase {
    private struct Stamp: Decodable { let at: Date }

    func testDatesWithAndWithoutFraction() throws {
        let withFraction = try ZiplineJSON.decoder.decode(Stamp.self, from: Data(#"{"at":"2026-11-29T18:20:00.123Z"}"#.utf8))
        let without = try ZiplineJSON.decoder.decode(Stamp.self, from: Data(#"{"at":"2026-11-29T18:20:00Z"}"#.utf8))
        XCTAssertEqual(without.at.timeIntervalSince1970, 1_795_976_400, accuracy: 0.001)
        XCTAssertEqual(withFraction.at.timeIntervalSince(without.at), 0.123, accuracy: 0.001)
        XCTAssertThrowsError(try ZiplineJSON.decoder.decode(Stamp.self, from: Data(#"{"at":"yesterday"}"#.utf8)))
    }

    private struct Stamped: Codable { let at: Date }

    func testDateEncodingKeepsMilliseconds() throws {
        for text in ["2025-11-04T12:20:45.300Z", "2026-01-30T19:42:09.529Z", "2026-11-29T18:20:00.000Z", "2026-11-29T18:20:00.001Z"] {
            let decoded = try ZiplineJSON.decoder.decode(Stamped.self, from: Data(#"{"at":"\#(text)"}"#.utf8))
            XCTAssertEqual(String(decoding: try ZiplineJSON.encoder.encode(decoded), as: UTF8.self), #"{"at":"\#(text)"}"#)
        }
    }

    func testJSONValueRoundTrip() throws {
        let json = #"{"a":[1,true,null,"x",{"b":2.5}]}"#
        let value = try ZiplineJSON.decoder.decode(JSONValue.self, from: Data(json.utf8))
        XCTAssertEqual(value, .object(["a": .array([.number(1), .bool(true), .null, .string("x"), .object(["b": .number(2.5)])])]))
        XCTAssertEqual(value["a"], .array([.number(1), .bool(true), .null, .string("x"), .object(["b": .number(2.5)])]))
        XCTAssertNil(value["missing"])
        XCTAssertEqual(String(decoding: try ZiplineJSON.encoder.encode(value), as: UTF8.self), json)
    }

    private struct Patch: Encodable, Sendable { var p: Clearable<String>? }

    func testClearableEncodesNull() throws {
        func encoded(_ patch: Patch) throws -> String { String(decoding: try ZiplineJSON.encoder.encode(patch), as: UTF8.self) }
        XCTAssertEqual(try encoded(Patch(p: nil)), "{}")
        XCTAssertEqual(try encoded(Patch(p: .clear)), #"{"p":null}"#)
        XCTAssertEqual(try encoded(Patch(p: .set("x"))), #"{"p":"x"}"#)
    }

    func testEncoderKeepsSlashesAndSortsKeys() throws {
        let data = try ZiplineJSON.encoder.encode(["b": "https://a/b", "a": "x"])
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"a":"x","b":"https://a/b"}"#)
    }
}
