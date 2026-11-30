import Foundation
import XCTest
import ZiplineKit

final class WebAuthnTests: XCTestCase {
    private func json(_ text: String) throws -> JSONValue {
        try ZiplineJSON.decoder.decode(JSONValue.self, from: Data(text.utf8))
    }

    private func assertDecodingError<T>(_ expression: @autoclosure () throws -> T, line: UInt = #line) {
        XCTAssertThrowsError(try expression(), line: line) {
            guard case ZiplineError.decoding = $0 else { return XCTFail("not .decoding: \($0)", line: line) }
        }
    }

    func testBase64URL() {
        XCTAssertEqual(WebAuthn.base64URLEncode(Data([0xfb, 0xff])), "-_8")
        XCTAssertEqual(WebAuthn.base64URLEncode(Data()), "")
        XCTAssertEqual(WebAuthn.base64URLDecode("-_8"), Data([0xfb, 0xff]))
        XCTAssertEqual(WebAuthn.base64URLDecode("AQ"), Data([0x01]))
        XCTAssertEqual(WebAuthn.base64URLDecode(""), Data())
        XCTAssertNil(WebAuthn.base64URLDecode("*"))
        XCTAssertNil(WebAuthn.base64URLDecode("A"))
    }

    func testBase64URLRoundTripsEveryLength() {
        for count in 0..<40 {
            let data = Data((0..<count).map { UInt8(($0 * 37 + 251) % 256) })
            let encoded = WebAuthn.base64URLEncode(data)
            XCTAssertFalse(encoded.contains { "+/=".contains($0) }, encoded)
            XCTAssertEqual(WebAuthn.base64URLDecode(encoded), data, "length:\(count)")
        }
    }

    func testChallengeFromOptions() throws {
        let response = try json(#"""
        {"id":"cid","options":{"challenge":"AAEC","rpId":"zip.example.com","timeout":60000,
         "allowCredentials":[{"id":"AQI","type":"public-key"}],"userVerification":"preferred"}}
        """#)

        XCTAssertEqual(
            try WebAuthn.challenge(fromOptionsResponse: response, cookie: "cid"),
            PasskeyChallenge(challenge: Data([0, 1, 2]), rpID: "zip.example.com",
                             allowedCredentialIDs: [Data([1, 2])], challengeCookie: "cid"))
    }

    func testChallengeWithoutAllowCredentials() throws {
        let response = try json(#"{"id":"cid","options":{"challenge":"AAEC","rpId":"zip.example.com"}}"#)

        XCTAssertEqual(try WebAuthn.challenge(fromOptionsResponse: response, cookie: "c").allowedCredentialIDs, [])
    }

    func testChallengeRejectsIncompleteOptions() throws {
        assertDecodingError(try WebAuthn.challenge(fromOptionsResponse: try json(#"{"id":"cid","options":{"rpId":"zip.example.com"}}"#), cookie: "c"))
        assertDecodingError(try WebAuthn.challenge(fromOptionsResponse: try json(#"{"id":"cid","options":{"challenge":"AAEC"}}"#), cookie: "c"))
        assertDecodingError(try WebAuthn.challenge(fromOptionsResponse: try json(#"{"id":"cid","options":{"challenge":"*","rpId":"z"}}"#), cookie: "c"))
        assertDecodingError(try WebAuthn.challenge(fromOptionsResponse: try json(#"{"id":"cid"}"#), cookie: "c"))
    }

    func testAssertionJSON() {
        let assertion = PasskeyAssertion(credentialID: Data([0xfb, 0xff]), clientDataJSON: Data([1]), authenticatorData: Data([2]),
                                         signature: Data([3]), userHandle: Data([4]))

        XCTAssertEqual(WebAuthn.assertionJSON(assertion), .object([
            "id": .string("-_8"),
            "rawId": .string("-_8"),
            "type": .string("public-key"),
            "response": .object([
                "clientDataJSON": .string("AQ"),
                "authenticatorData": .string("Ag"),
                "signature": .string("Aw"),
                "userHandle": .string("BA"),
            ]),
            "clientExtensionResults": .object([:]),
            "authenticatorAttachment": .string("platform"),
        ]))
    }

    func testAssertionJSONOmitsMissingUserHandle() {
        let assertion = PasskeyAssertion(credentialID: Data([1]), clientDataJSON: Data([1]), authenticatorData: Data([2]),
                                         signature: Data([3]), userHandle: nil)

        guard case .object(let response)? = WebAuthn.assertionJSON(assertion)["response"] else { return XCTFail("no response") }
        XCTAssertEqual(Set(response.keys), ["clientDataJSON", "authenticatorData", "signature"])
    }

    func testRegistrationJSON() {
        let registration = PasskeyRegistration(credentialID: Data([0xfb, 0xff]), clientDataJSON: Data([1]), attestationObject: Data([2]))

        XCTAssertEqual(WebAuthn.registrationJSON(registration), .object([
            "id": .string("-_8"),
            "rawId": .string("-_8"),
            "type": .string("public-key"),
            "response": .object([
                "clientDataJSON": .string("AQ"),
                "attestationObject": .string("Ag"),
                "transports": .array([.string("internal"), .string("hybrid")]),
            ]),
            "clientExtensionResults": .object([:]),
            "authenticatorAttachment": .string("platform"),
        ]))
    }

    func testCreationOptions() throws {
        let options = try PasskeyCreationOptions(json: try json(#"""
        {"challenge":"AAEC","rp":{"id":"zip.example.com","name":"Zipline"},
         "user":{"id":"AQI","name":"u","displayName":"u"},
         "pubKeyCredParams":[{"alg":-7,"type":"public-key"}],
         "excludeCredentials":[{"id":"Aw","type":"public-key","transports":["internal"]}]}
        """#))

        XCTAssertEqual(options.challenge, Data([0, 1, 2]))
        XCTAssertEqual(options.rpID, "zip.example.com")
        XCTAssertEqual(options.userID, Data([1, 2]))
        XCTAssertEqual(options.userName, "u")
        XCTAssertEqual(options.excludeCredentialIDs, [Data([3])])
    }

    func testCreationOptionsRejectsIncompleteJSON() throws {
        assertDecodingError(try PasskeyCreationOptions(json: try json(#"{"challenge":"AAEC","rp":{"name":"Zipline"},"user":{"id":"AQI","name":"u"}}"#)))
        assertDecodingError(try PasskeyCreationOptions(json: try json(#"{"challenge":"AAEC","rp":{"id":"z"},"user":{"name":"u"}}"#)))
        assertDecodingError(try PasskeyCreationOptions(json: try json(#"{"rp":{"id":"z"},"user":{"id":"AQI","name":"u"}}"#)))
    }
}
