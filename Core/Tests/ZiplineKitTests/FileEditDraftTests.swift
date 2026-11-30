import Foundation
import XCTest
import ZiplineKit

final class FileEditDraftTests: XCTestCase {
    private func file(maxViews: Int? = nil, favorite: Bool? = false, password: Bool? = false) -> ZiplineFile {
        ZiplineFile(
            id: "f1", name: "aB3x.png", type: "image/png", size: 10, createdAt: Date(timeIntervalSince1970: 0),
            originalName: "cat.png", maxViews: maxViews, favorite: favorite, password: password,
            tags: [Tag(id: "t1", name: "animal", color: "#FF0000")]
        )
    }

    func testDraftStartsFromTheFile() {
        let draft = FileEditDraft(file: file(maxViews: 5, favorite: true))
        XCTAssertEqual(draft.name, "aB3x.png")
        XCTAssertEqual(draft.originalName, "cat.png")
        XCTAssertEqual(draft.tagIDs, ["t1"])
        XCTAssertEqual(draft.maxViews, 5)
        XCTAssertTrue(draft.favorite)
        XCTAssertEqual(draft.newPassword, "")
        XCTAssertFalse(draft.removePassword)
    }

    func testUnchangedDraftProducesAnEmptyPatch() {
        let original = file(maxViews: 5)
        let draft = FileEditDraft(file: original)
        XCTAssertEqual(draft.patch(for: original), FilePatch())
        XCTAssertFalse(draft.hasChanges(for: original))
    }

    func testOnlyChangedFieldsAreSent() {
        let original = file()
        var draft = FileEditDraft(file: original)
        draft.name = "  new-name.png "
        draft.favorite = true
        XCTAssertEqual(draft.patch(for: original), FilePatch(favorite: true, name: "new-name.png"))
        XCTAssertTrue(draft.hasChanges(for: original))
    }

    func testEmptyNameIsNotSent() {
        let original = file()
        var draft = FileEditDraft(file: original)
        draft.name = "   "
        XCTAssertEqual(draft.patch(for: original), FilePatch())
    }

    func testTagsAreSentSortedWhenChanged() {
        let original = file()
        var draft = FileEditDraft(file: original)
        draft.tagIDs = ["t3", "t2"]
        XCTAssertEqual(draft.patch(for: original).tags, ["t2", "t3"])
        draft.tagIDs = []
        XCTAssertEqual(draft.patch(for: original).tags, [])            // all tags removed
    }

    func testPasswordSetAndRemove() {
        let original = file(password: true)
        var draft = FileEditDraft(file: original)
        draft.newPassword = "hunter2"
        XCTAssertEqual(draft.patch(for: original).password, .set("hunter2"))
        draft.removePassword = true                                     // removal takes precedence
        XCTAssertEqual(draft.patch(for: original).password, .clear)
    }

    func testClearingMaxViewsSendsZeroBecauseTheServerRejectsNull() {
        let original = file(maxViews: 5)
        var draft = FileEditDraft(file: original)
        draft.maxViews = nil
        XCTAssertEqual(draft.patch(for: original).maxViews, 0)
        draft.maxViews = 9
        XCTAssertEqual(draft.patch(for: original).maxViews, 9)
    }

    func testUnlimitedStaysUnlimited() {
        // The server gives unlimited as null or 0: an empty field is no change for either.
        for stored in [nil, 0] as [Int?] {
            let original = file(maxViews: stored)
            let draft = FileEditDraft(file: original)
            XCTAssertNil(draft.maxViews)
            XCTAssertNil(draft.patch(for: original).maxViews)
        }
    }

    /// The server rejects an empty original name with 400 (min(1)): a cleared field isn't sent.
    func testClearedOriginalNameIsNotSent() {
        let withName = file()
        var draft = FileEditDraft(file: withName)
        draft.originalName = "  "
        XCTAssertNil(draft.patch(for: withName).originalName)
        XCTAssertFalse(draft.hasChanges(for: withName))
        draft.originalName = "IMG_2.HEIC"
        XCTAssertEqual(draft.patch(for: withName).originalName, "IMG_2.HEIC")
    }
}
