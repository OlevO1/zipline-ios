import XCTest
@testable import ZiplineKit

final class SettingsDiffTests: XCTestCase {
    private func changes(_ original: [String: JSONValue], _ edited: [String: JSONValue]) -> [String: JSONValue] {
        SettingsDiff.changes(original: .object(original), edited: .object(edited))
    }

    func testNoChangesEmpty() {
        let settings: [String: JSONValue] = ["coreReturnHttpsUrls": .bool(false), "x": .number(1)]
        XCTAssertEqual(changes(settings, settings), [:])
    }

    func testTopLevelLeafChange() {
        XCTAssertEqual(
            changes(["coreReturnHttpsUrls": .bool(false), "x": .number(1)],
                    ["coreReturnHttpsUrls": .bool(true), "x": .number(1)]),
            ["coreReturnHttpsUrls": .bool(true)])
    }

    func testObjectValueReplacedWhole() {
        XCTAssertEqual(
            changes(["a": .object(["b": .number(1), "c": .number(2)])],
                    ["a": .object(["b": .number(1), "c": .number(3)])]),
            ["a": .object(["b": .number(1), "c": .number(3)])])
    }

    func testArrayReplacedWhole() {
        XCTAssertEqual(
            changes(["d": .array([.string("x"), .string("y")])], ["d": .array([.string("x")])]),
            ["d": .array([.string("x")])])
    }

    func testNullToValue() {
        XCTAssertEqual(changes(["e": .null], ["e": .string("v")]), ["e": .string("v")])
    }

    func testValueToNull() {
        XCTAssertEqual(changes(["e": .string("v")], ["e": .null]), ["e": .null])
    }

    func testNonObjectInputGivesNoChanges() {
        XCTAssertEqual(SettingsDiff.changes(original: .null, edited: .object(["a": .bool(true)])), [:])
    }

    func testSplitKeyAtFirstUppercase() {
        XCTAssertEqual(SettingsDiff.split(key: "coreReturnHttpsUrls").section, "core")
        XCTAssertEqual(SettingsDiff.split(key: "coreReturnHttpsUrls").name, "ReturnHttpsUrls")
        XCTAssertEqual(SettingsDiff.split(key: "chunksEnabled").section, "chunks")
        XCTAssertEqual(SettingsDiff.split(key: "tampered").section, "tampered")
        XCTAssertEqual(SettingsDiff.split(key: "tampered").name, "tampered")
    }
}
