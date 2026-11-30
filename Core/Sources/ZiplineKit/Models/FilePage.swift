/// Response of `GET /api/user/files`: one page of files, plus (if the server provides them) the total count and page count.
public struct FilePage: Decodable, Sendable {
    public var page: [ZiplineFile]
    public var total: Int?
    public var pages: Int?

    public init(page: [ZiplineFile], total: Int? = nil, pages: Int? = nil) {
        self.page = page
        self.total = total
        self.pages = pages
    }
}
