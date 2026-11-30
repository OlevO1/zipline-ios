import ZiplineKit

/// The four actions of the Maintenance screen.
enum MaintenanceAction: Hashable {
    case clearTemp
    case clearZeros(count: Int)
    case requerySizes
    case thumbnails(rerun: Bool)

    var title: String {
        switch self {
        case .clearTemp: "Delete Temporary Files"
        case .clearZeros(let count): count.counted("empty file")
        case .requerySizes: "Recalculate Sizes"
        case .thumbnails: "Generate Thumbnails"
        }
    }

    var confirmTitle: String {
        switch self {
        case .clearTemp, .clearZeros: "Delete"
        case .requerySizes: "Recalculate"
        case .thumbnails: "Generate"
        }
    }

    var isDestructive: Bool {
        switch self {
        case .clearTemp, .clearZeros: true
        case .requerySizes, .thumbnails: false
        }
    }

    var doneMessage: String {
        switch self {
        case .clearTemp: "Temporary files deleted"
        case .clearZeros(let count): "\(count.counted("empty file")) deleted"
        case .requerySizes: "Sizes recalculated"
        case .thumbnails: "Thumbnail generation started"
        }
    }
}
