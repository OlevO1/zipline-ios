import Foundation
import XCTest
import ZiplineKit

final class ModelsTests: XCTestCase {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try ZiplineJSON.decoder.decode(T.self, from: Data(json.utf8))
    }

    private func decodeFixture<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
        try decode(T.self, try fixture(name))
    }

    private struct UserEnvelope: Decodable { let user: User }
    private struct ActivityEnvelope: Decodable { let series: [ActivityDay] }
    private struct SessionsEnvelope: Decodable { let current: LoginSession?; let other: [LoginSession] }

    func testDecodeEveryFixture() throws {
        // Expected values come from the fixture, so they stay valid after re-recording.
        let fileJSON = try fixtureJSON("file")
        let file = try decodeFixture(ZiplineFile.self, "file")
        XCTAssertEqual(file.id, fileJSON["id"]?.stringValue)
        XCTAssertEqual(file.name, fileJSON["name"]?.stringValue)
        XCTAssertEqual(file.size, fileJSON["size"]?.int64Value)
        XCTAssertEqual(file.url, fileJSON["url"]?.stringValue)
        XCTAssertEqual(file.password, fileJSON["password"]?.boolValue)
        XCTAssertEqual(file.thumbnail?.path, fileJSON["thumbnail"]?["path"]?.stringValue)
        XCTAssertEqual(file.tags?.map(\.id), fileJSON["tags"]?.arrayValue.compactMap { $0["id"]?.stringValue })

        let pageJSON = try fixtureJSON("files-page")
        let page = try decodeFixture(FilePage.self, "files-page")
        XCTAssertFalse(page.page.isEmpty)
        XCTAssertEqual(page.page.map(\.id), pageJSON["page"]?.arrayValue.compactMap { $0["id"]?.stringValue })
        XCTAssertEqual(page.total, pageJSON["total"]?.intValue)
        XCTAssertEqual(page.pages, pageJSON["pages"]?.intValue)
        XCTAssertEqual(page.page.map { $0.deletesAt != nil }, pageJSON["page"]?.arrayValue.map { $0["deletesAt"] != .null })

        let folderJSON = try fixtureJSON("folder")
        let folder = try decodeFixture(Folder.self, "folder")
        XCTAssertEqual(folder.files?.count, folderJSON["files"]?.arrayValue.count)
        XCTAssertEqual(folder.children?.map(\.fileCount), folderJSON["children"]?.arrayValue.map { $0["_count"]?["files"]?.intValue })
        XCTAssertEqual(try decodeFixture([Folder].self, "folders").map(\.name),
                       try fixtureJSON("folders").arrayValue.compactMap { $0["name"]?.stringValue })
        XCTAssertEqual(try decodeFixture(Tag.self, "tag").fileCount, try fixtureJSON("tag")["files"].map { $0.arrayValue.count })

        let shortJSON = try fixtureJSON("short-url")
        let short = try decodeFixture(ShortURL.self, "short-url")
        XCTAssertEqual(short.code, shortJSON["code"]?.stringValue)
        XCTAssertEqual(short.vanity, shortJSON["vanity"]?.stringValue)
        XCTAssertEqual(short.maxViews, shortJSON["maxViews"]?.intValue)
        XCTAssertEqual(short.url, shortJSON["url"]?.stringValue)

        let statsJSON = try fixtureJSON("user-stats")
        let stats = try decodeFixture(UserStats.self, "user-stats")
        XCTAssertEqual(stats.storageUsed, statsJSON["storageUsed"]?.int64Value)
        XCTAssertEqual(stats.filesUploaded, statsJSON["filesUploaded"]?.intValue)
        XCTAssertEqual(stats.sortTypeCount?.count, { if case .object(let o)? = statsJSON["sortTypeCount"] { o.count } else { nil } }())

        XCTAssertEqual(try decodeFixture(ActivityEnvelope.self, "activity").series.map(\.uploads),
                       try fixtureJSON("activity")["series"]?.arrayValue.compactMap { $0["uploads"]?.intValue })
        let sessionsJSON = try fixtureJSON("sessions")
        let sessions = try decodeFixture(SessionsEnvelope.self, "sessions")
        XCTAssertEqual(sessions.current == nil, sessionsJSON["current"] == .null)
        XCTAssertEqual(sessions.other.map(\.client), sessionsJSON["other"]?.arrayValue.map { $0["client"]?.stringValue })
        XCTAssertEqual(try decodeFixture([Passkey].self, "passkeys").map(\.name),
                       try fixtureJSON("passkeys").arrayValue.compactMap { $0["name"]?.stringValue })

        let inviteJSON = try fixtureJSON("invite")
        let invite = try decodeFixture(Invite.self, "invite")
        XCTAssertEqual(invite.code, inviteJSON["code"]?.stringValue)
        XCTAssertEqual(invite.maxUses, inviteJSON["maxUses"]?.intValue)
        XCTAssertEqual(invite.expiresAt == nil, inviteJSON["expiresAt"] == .null)

        let exportJSON = try XCTUnwrap(try fixtureJSON("export").arrayValue.first)
        let export = try XCTUnwrap(try decodeFixture([UserExport].self, "export").first)
        XCTAssertEqual(export.completed, exportJSON["completed"]?.boolValue)
        XCTAssertEqual(export.size.map(String.init), exportJSON["size"]?.stringValue, "the size arrives as text")
        XCTAssertEqual(export.files, exportJSON["files"]?.intValue)

        let userJSON = try XCTUnwrap(try fixtureJSON("user")["user"])
        let user = try decodeFixture(UserEnvelope.self, "user").user
        XCTAssertEqual(user.role.rawValue, userJSON["role"]?.stringValue)
        XCTAssertEqual(user.totpEnabled, userJSON["totpEnabled"]?.boolValue)
        XCTAssertEqual(user.oauthProviders?.count, userJSON["oauthProviders"]?.arrayValue.count)

        // belongs to the upload code (UploadedFile); here only the shape: valid JSON with the expected keys.
        XCTAssertNotNil(try fixtureJSON("upload")["files"])
        XCTAssertNotNil(try fixtureJSON("partial-chunk")["partialToken"])
        XCTAssertNotNil(try fixtureJSON("totp-enroll")["secret"])
    }

    func testUnknownKeysIgnored() throws {
        guard case .object(var object) = try decodeFixture(JSONValue.self, "file") else { return XCTFail() }
        object["newField"] = .number(1)
        let json = String(decoding: try ZiplineJSON.encoder.encode(JSONValue.object(object)), as: UTF8.self)
        XCTAssertEqual(try decode(ZiplineFile.self, json).id, object["id"]?.stringValue)
    }

    func testOnlyRequiredKeys() throws {
        let file = try decode(ZiplineFile.self, #"{"id":"a","name":"b.png","type":"image/png","size":1,"createdAt":"2026-11-29T18:20:00Z"}"#)
        XCTAssertEqual(file, ZiplineFile(id: "a", name: "b.png", type: "image/png", size: 1,
                                         createdAt: Date(timeIntervalSince1970: 1_795_976_400)))
        XCTAssertNil(file.originalName)
        XCTAssertNil(file.tags)
        XCTAssertNil(file.thumbnail)
        XCTAssertNil(file.url)
        XCTAssertThrowsError(try decode(ZiplineFile.self, #"{"id":"a","name":"b.png","type":"image/png","createdAt":"2026-11-29T18:20:00Z"}"#))
    }

    func testFileKind() throws {
        let kinds: [String: FileKind] = ["image/png": .image, "video/mp4": .video, "audio/mpeg": .audio, "text/plain": .text,
                                         "application/json": .text, "application/pdf": .pdf, "application/zip": .other,
                                         "IMAGE/JPEG": .image, "": .other]
        for (type, kind) in kinds {
            let file = ZiplineFile(id: "a", name: "a", type: type, size: 1, createdAt: Date())
            XCTAssertEqual(file.kind, kind, type)
        }
    }

    func testSizeAsNumberOrString() throws {
        let number = try decode(ZiplineFile.self, #"{"id":"a","name":"b","type":"t","size":123,"createdAt":"2026-11-29T18:20:00Z"}"#)
        let string = try decode(ZiplineFile.self, #"{"id":"a","name":"b","type":"t","size":"123","createdAt":"2026-11-29T18:20:00Z"}"#)
        XCTAssertEqual(number.size, 123)
        XCTAssertEqual(string.size, 123)
        XCTAssertThrowsError(try decode(ZiplineFile.self, #"{"id":"a","name":"b","type":"t","size":"sok","createdAt":"2026-11-29T18:20:00Z"}"#))
    }

    func testFileEncodesBack() throws {
        let file = try decodeFixture(ZiplineFile.self, "file")
        XCTAssertEqual(try ZiplineJSON.decoder.decode(ZiplineFile.self, from: ZiplineJSON.encoder.encode(file)), file)
        let folder = try decodeFixture(Folder.self, "folder")
        XCTAssertEqual(try ZiplineJSON.decoder.decode(Folder.self, from: ZiplineJSON.encoder.encode(folder)), folder)
    }

    func testFolderFields() throws {
        let json = try fixtureJSON("folder")
        let folder = try decodeFixture(Folder.self, "folder")
        XCTAssertEqual(folder.isPublic, json["public"]?.boolValue, "the server key is `public`")
        XCTAssertEqual(folder.allowUploads, json["allowUploads"]?.boolValue)
        XCTAssertEqual(folder.parentId, json["parentId"]?.stringValue)
        XCTAssertEqual(folder.fileCount, json["_count"]?["files"]?.intValue, "the count is `_count.files`")
        let hand = try decode(Folder.self, #"{"id":"F","name":"n","public":true,"parentId":"P","_count":{"files":4,"children":1}}"#)
        XCTAssertEqual(hand.isPublic, true)
        XCTAssertEqual(hand.parentId, "P")
        XCTAssertEqual(hand.fileCount, 4)
    }

    func testFileQueryItems() {
        var q = FileQuery()
        XCTAssertEqual(q.queryItems, [.init(name: "page", value: "1"), .init(name: "perpage", value: "50"), .init(name: "filter", value: "none"),
                                      .init(name: "sortBy", value: "createdAt"), .init(name: "order", value: "desc")])
        q.mediaOnly = true
        q.favoritesOnly = true
        q.search = FileSearch(field: .tags, text: "t1,t2")
        q.folderID = "F"
        q.sort = .size
        q.ascending = true
        q.page = 3
        XCTAssertEqual(q.queryItems, [.init(name: "page", value: "3"), .init(name: "perpage", value: "50"), .init(name: "filter", value: "dashboard"),
                                      .init(name: "favorite", value: "true"), .init(name: "sortBy", value: "size"), .init(name: "order", value: "asc"),
                                      .init(name: "searchField", value: "tags"), .init(name: "searchQuery", value: "t1,t2"),
                                      .init(name: "folder", value: "F")])
        XCTAssertFalse(q.queryItems.contains { $0.value == "all" })
        q.search = FileSearch(field: .name, text: "  ")
        XCTAssertFalse(q.queryItems.contains { $0.name == "searchQuery" })
    }

    func testPerPageClamped() {
        var q = FileQuery()
        q.perPage = 0
        XCTAssertEqual(q.queryItems.first { $0.name == "perpage" }?.value, "1")
        q.perPage = 500
        XCTAssertEqual(q.queryItems.first { $0.name == "perpage" }?.value, "100")
        q.page = 0
        XCTAssertEqual(q.queryItems.first { $0.name == "page" }?.value, "1")
    }

    func testPatchesEncode() throws {
        func json(_ value: some Encodable) throws -> String { String(decoding: try ZiplineJSON.encoder.encode(value), as: UTF8.self) }
        XCTAssertEqual(try json(FilePatch()), "{}")
        XCTAssertEqual(try json(FilePatch(password: .clear)), #"{"password":null}"#)
        XCTAssertEqual(try json(FilePatch(favorite: true, maxViews: 2, originalName: "o", name: "n", tags: ["T"])),
                       #"{"favorite":true,"maxViews":2,"name":"n","originalName":"o","tags":["T"]}"#)
        XCTAssertEqual(try json(FolderPatch(isPublic: true, parentId: .clear)), #"{"isPublic":true,"parentId":null}"#)
        XCTAssertEqual(try json(ShortURLPatch(vanity: .clear, maxViews: .set(3))), #"{"maxViews":3,"vanity":null}"#)
        XCTAssertEqual(try json(UserPatch(password: "n", currentPassword: "o")), #"{"currentPassword":"o","password":"n"}"#)
        XCTAssertEqual(try json(AdminUserPatch(role: .admin, avatar: "https://a/b.png")), #"{"avatar":"https://a/b.png","role":"ADMIN"}"#)
    }
}
