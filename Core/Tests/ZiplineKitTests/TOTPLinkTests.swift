import XCTest
@testable import ZiplineKit

final class TOTPLinkTests: XCTestCase {
    func testTOTPLink() {
        XCTAssertEqual(TOTPLink.url(username: "alice", secret: "JBSWY3DPEHPK3PXP").absoluteString,
                       "otpauth://totp/Zipline:alice?secret=JBSWY3DPEHPK3PXP&issuer=Zipline")
        XCTAssertEqual(TOTPLink.url(username: "john doe", secret: "ABC").absoluteString,
                       "otpauth://totp/Zipline:john%20doe?secret=ABC&issuer=Zipline")
    }
}
