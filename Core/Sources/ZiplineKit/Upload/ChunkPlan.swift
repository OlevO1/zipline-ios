import Foundation

/// The server's chunking settings (`/api/server/public` → `chunks`, `files.maxFileSize`), in bytes.
public struct ChunkConfig: Sendable, Equatable {
    public let enabled: Bool, threshold: Int64, chunkSize: Int64, maxFileSize: Int64?

    public init(enabled: Bool, threshold: Int64, chunkSize: Int64, maxFileSize: Int64?) {
        self.enabled = enabled
        self.threshold = threshold
        self.chunkSize = chunkSize
        self.maxFileSize = maxFileSize
    }

    public init(_ config: ServerPublicConfig) {
        self.init(enabled: config.chunks.enabled,
                  threshold: ByteSize.parse(config.chunks.max) ?? Self.fallback.threshold,
                  chunkSize: ByteSize.parse(config.chunks.size) ?? Self.fallback.chunkSize,
                  maxFileSize: ByteSize.parse(config.files.maxFileSize))
    }

    /// For an offline launch (no server config yet): Zipline's defaults, without a size limit.
    public static let fallback = ChunkConfig(enabled: true, threshold: 99_614_720, chunkSize: 26_214_400, maxFileSize: nil)
}

public enum ChunkPlan {
    /// Byte ranges of the chunks (inclusive), or nil if the file goes in one piece (it is chunked only when `size > threshold`).
    public static func ranges(size: Int64, config: ChunkConfig) -> [ClosedRange<Int64>]? {
        guard config.enabled, size > config.threshold, config.chunkSize > 0 else { return nil }
        return stride(from: 0, to: size, by: Int(config.chunkSize)).map { start in
            start...(min(start + config.chunkSize, size) - 1)
        }
    }
}
