import Foundation
import XCTest
import ZiplineKit

final class GalleryCriteriaTests: XCTestCase {
    func testDefaultsAreNewestFirstWithoutFilters() {
        let query = GalleryCriteria().apply(to: FileQuery())
        XCTAssertEqual(query.sort, .createdAt)
        XCTAssertFalse(query.ascending)
        XCTAssertFalse(query.mediaOnly)
        XCTAssertFalse(query.favoritesOnly)
        XCTAssertNil(query.search)
    }

    func testFilters() {
        var criteria = GalleryCriteria()
        criteria.filter = .media
        XCTAssertTrue(criteria.apply(to: FileQuery()).mediaOnly)
        XCTAssertFalse(criteria.apply(to: FileQuery()).favoritesOnly)
        criteria.filter = .favorites
        XCTAssertFalse(criteria.apply(to: FileQuery()).mediaOnly)
        XCTAssertTrue(criteria.apply(to: FileQuery()).favoritesOnly)
    }

    func testSortMapping() {
        let expected: [(GallerySort, FileSort, Bool)] = [
            (.newest, .createdAt, false),
            (.oldest, .createdAt, true),
            (.name, .name, true),
            (.size, .size, false),
            (.views, .views, false),
            (.expiry, .deletesAt, true),
        ]
        for (sort, field, ascending) in expected {
            var criteria = GalleryCriteria()
            criteria.sort = sort
            let query = criteria.apply(to: FileQuery())
            XCTAssertEqual(query.sort, field, "\(sort)")
            XCTAssertEqual(query.ascending, ascending, "\(sort)")
        }
    }

    func testTextSearchIsTrimmedAndEmptyMeansNoSearch() {
        var criteria = GalleryCriteria()
        criteria.searchField = .originalName
        criteria.searchText = "  cat "
        XCTAssertEqual(criteria.apply(to: FileQuery()).search, FileSearch(field: .originalName, text: "cat"))
        criteria.searchText = "   "
        XCTAssertNil(criteria.apply(to: FileQuery()).search)
    }

    func testTagSearchUsesSelectedIDsNotTheText() {
        var criteria = GalleryCriteria()
        criteria.searchField = .tags
        criteria.searchText = "this is not sent"
        XCTAssertNil(criteria.apply(to: FileQuery()).search)        // no tag selected
        criteria.tagIDs = ["b", "a"]
        XCTAssertEqual(criteria.apply(to: FileQuery()).search, FileSearch(field: .tags, text: "a,b"))
    }

    func testKeepsFolderAndPageSize() {
        var base = FileQuery()
        base.folderID = "mappa"
        base.perPage = 30
        var criteria = GalleryCriteria()
        criteria.sort = .size
        let query = criteria.apply(to: base)
        XCTAssertEqual(query.folderID, "mappa")
        XCTAssertEqual(query.perPage, 30)
    }

    func testTitles() {
        XCTAssertEqual(GalleryFilter.allCases.map(\.title), ["All Files", "Media Only", "Favorites"])
        XCTAssertEqual(GallerySort.allCases.map(\.title), ["Newest", "Oldest", "Name", "Size", "Views", "Expiration"])
        XCTAssertEqual(FileSearchField.allCases.map(GalleryCriteria.title), ["Name", "Original Name", "Type", "Tag", "ID"])
    }
}
