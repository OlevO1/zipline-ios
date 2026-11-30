import Foundation

/// Summary of the upload queue for the status bar: "<k>/<n> uploaded · <percent>%".
public struct UploadSummary: Sendable, Equatable {
    /// Excluding cancelled ones.
    public let total: Int
    public let finished: Int
    public let failed: Int
    /// Weighted by bytes, 0–100.
    public let percent: Int

    public init(jobs: [UploadJob]) {
        self.init(states: jobs.map { ($0.state, $0.source.size) })
    }

    public init(states: [(state: UploadJob.State, size: Int64)]) {
        var total = 0, finished = 0, failed = 0
        var sentBytes = 0.0, allBytes = 0.0
        for (state, size) in states {
            let bytes = Double(max(0, size))
            switch state {
            case .cancelled:
                continue
            case .waiting:
                break
            case .uploading(let sent, let all):
                // The multipart body is larger than the file, so the ratio is projected onto the file size.
                if all > 0 { sentBytes += bytes * min(1, max(0, Double(sent) / Double(all))) }
            case .done:
                finished += 1
                sentBytes += bytes
            case .failed:
                failed += 1
            }
            total += 1
            allBytes += bytes
        }
        self.total = total
        self.finished = finished
        self.failed = failed
        if allBytes > 0 {
            percent = Int(sentBytes / allBytes * 100)
        } else {
            percent = total > 0 && finished == total ? 100 : 0
        }
    }

    public var title: String {
        failed > 0 ? "\(finished)/\(total) uploaded · \(failed) failed" : "\(finished)/\(total) uploaded · \(percent)%"
    }
}
