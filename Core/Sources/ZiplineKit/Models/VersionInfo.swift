/// `GET /api/version`: the running version (`details.version`) and the latest release (`data.latest.tag`).
public struct VersionInfo: Codable, Sendable, Hashable {
    public var version: String
    public var latest: String?
    public var isUpstream: Bool?
    public var isLatest: Bool?

    public init(version: String, latest: String? = nil, isUpstream: Bool? = nil, isLatest: Bool? = nil) {
        self.version = version
        self.latest = latest
        self.isUpstream = isUpstream
        self.isLatest = isLatest
    }
}
