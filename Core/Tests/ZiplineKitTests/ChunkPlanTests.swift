import XCTest
import ZiplineKit

final class ChunkPlanTests: XCTestCase {
    private let mib: Int64 = 1_048_576

    func testChunkPlanDisabledOrSmall() {
        XCTAssertNil(ChunkPlan.ranges(size: 200 * mib, config: .init(enabled: false, threshold: 95 * mib, chunkSize: 25 * mib, maxFileSize: nil)))
        XCTAssertNil(ChunkPlan.ranges(size: 95 * mib, config: .init(enabled: true, threshold: 95 * mib, chunkSize: 25 * mib, maxFileSize: nil)))
        XCTAssertNil(ChunkPlan.ranges(size: 60 * mib, config: .init(enabled: true, threshold: 95 * mib, chunkSize: 25 * mib, maxFileSize: nil)))
    }

    func testChunkPlanRanges() {
        XCTAssertEqual(ChunkPlan.ranges(size: 100 * mib, config: .init(enabled: true, threshold: 95 * mib, chunkSize: 25 * mib, maxFileSize: nil)),
                       [0...26_214_399, 26_214_400...52_428_799, 52_428_800...78_643_199, 78_643_200...104_857_599])
    }

    func testChunkPlanPartialLast() {
        let ranges = ChunkPlan.ranges(size: 60 * mib, config: .init(enabled: true, threshold: 50 * mib, chunkSize: 25 * mib, maxFileSize: nil))
        XCTAssertEqual(ranges?.count, 3)
        XCTAssertEqual(ranges?.last, 50 * mib...(60 * mib - 1))
    }

    func testChunkConfigFromServer() throws {
        let json = #"""
        {"oauth":{"bypassLocalLogin":false,"loginOnly":false},
         "oauthEnabled":{"discord":false,"github":false,"google":false,"oidc":false},
         "website":{"title":"Zipline","tos":false},"features":{"oauthRegistration":false,"userRegistration":false},
         "mfa":{"passkeys":false},
         "files":{"maxFileSize":"1gb","defaultFormat":"random","maxExpiration":null,"extensionlessUrls":false},
         "chunks":{"max":"95mb","size":"25mb","enabled":true},"firstSetup":false,"domains":[],"returnHttps":true}
        """#
        let config = try JSONDecoder().decode(ServerPublicConfig.self, from: Data(json.utf8))
        XCTAssertEqual(ChunkConfig(config), ChunkConfig(enabled: true, threshold: 99_614_720, chunkSize: 26_214_400, maxFileSize: 1_073_741_824))
    }

    func testChunkConfigFallback() {
        XCTAssertEqual(ChunkConfig.fallback, ChunkConfig(enabled: true, threshold: 99_614_720, chunkSize: 26_214_400, maxFileSize: nil))
    }
}
