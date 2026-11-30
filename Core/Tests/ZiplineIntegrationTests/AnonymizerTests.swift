import Foundation
import XCTest
import ZiplineKit

/// The recorder's anonymizer (always runs, even without a live server): nothing personal may remain in a fixture.
final class AnonymizerTests: XCTestCase {
    func testHidesPersonalData() throws {
        let raw = #"""
        {"id":"cm1","userId":"u9","folderId":"cm7","name":"holiday 2026.jpg","originalName":"IMG_1234.HEIC",
         "url":"/i/holiday 2026.jpg","username":"alice","token":"secret-token","avatar":"data:image/png;base64,AAA",
         "thumbnail":{"path":".thumbnail.cm1.jpg"},"destination":"https://private.example/x","vanity":"hidden-slug",
         "size":123,"favorite":true,"password":false,
         "children":[{"id":"cm7","name":"Private folder"}],
         "passkeys":[{"id":"pk1","name":"YubiKey","reg":{"webauthn":{"id":"H9BAH5KP","publicKey":"pUBLICkEY"}}}],
         "short":{"url":"https://zipline.example.com/go/hidden-slug","code":"aB3x"}}
        """#
        var anonymizer = Anonymizer()
        let value = anonymizer.clean(try ZiplineJSON.decoder.decode(JSONValue.self, from: Data(raw.utf8)), key: nil)
        let text = String(decoding: try ZiplineJSON.encoder.encode(value), as: UTF8.self)

        for secret in ["cm1", "u9", "holiday", "IMG_1234", "alice", "secret-token", "AAA", "private.example", "hidden-slug", "Private", "aB3x",
                       "pk1", "YubiKey", "H9BAH5KP", "pUBLICkEY"] {
            XCTAssertFalse(text.contains(secret), "still present:\(secret)")
        }
        // Sorted keys: children[0].name → file-1, name → file-2.jpg, originalName → file-3.HEIC.
        XCTAssertEqual(value["name"], .string("file-2.jpg"))
        XCTAssertEqual(value["originalName"], .string("file-3.HEIC"))
        XCTAssertEqual(value["url"], .string("/i/file-2.jpg"), "the name and the link are replaced with the same value")
        XCTAssertEqual(value["folderId"], value["children"].flatMap { if case .array(let a) = $0 { a.first?["id"] } else { nil } },
                       "ID references match")
        XCTAssertEqual(value["avatar"], .null)
        XCTAssertEqual(value["username"], .string("user"))
        XCTAssertEqual(value["size"], .number(123))
        XCTAssertEqual(value["password"], .bool(false))
        XCTAssertEqual(value["short"]?["url"], .string("https://i.example.com/go/file-5"))
        guard case .array(let passkeys)? = value["passkeys"] else { return XCTFail("passkeys") }
        XCTAssertEqual(passkeys.first?["reg"], .null)
        var again = Anonymizer()
        XCTAssertEqual(again.clean(try ZiplineJSON.decoder.decode(JSONValue.self, from: Data(raw.utf8)), key: nil), value, "deterministic")
    }
}
