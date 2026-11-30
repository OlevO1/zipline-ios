import SwiftUI
import ZiplineKit

/// Square thumbnail of a file (grid cell rules): image, video thumbnail or icon,
/// badges (favorite, expiring) at the top right; a password-protected file gets a lock instead.
public struct FileThumbnail: View {
    private let file: ZiplineFile
    private let client: ZiplineClient
    private let size: CGFloat

    public init(file: ZiplineFile, client: ZiplineClient, size: CGFloat) {
        self.file = file
        self.client = client
        self.size = size
    }

    public var body: some View {
        ZStack {
            Theme.placeholderBackground
            content
        }
        .frame(width: size, height: size)
        .clipped()
        .overlay(alignment: .topTrailing) { FileBadges(file: file) }
        .overlay(alignment: .bottomLeading) {
            if file.kind == .video {
                Image(systemName: "play.fill")
                    .font(.caption)
                    .foregroundStyle(.white)
                    .padding(5)
                    .background(.black.opacity(0.5), in: .circle)
                    .padding(4)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Formatters.accessibilityLabel(for: file))
    }

    @ViewBuilder private var content: some View {
        if file.password == true {
            // The server hands out a password-protected file's content only with the password, even to the owner (raw.ts, 3018).
            FileIcon(systemImage: "lock.fill", caption: Formatters.fileExtension(file.name), name: nil)
        } else {
            openContent
        }
    }

    @ViewBuilder private var openContent: some View {
        switch file.kind {
        case .image:
            RemoteImage(client.rawRequest(fileID: file.id), client: client, maxPixelSize: size)
        case .video:
            if let request = client.thumbnailRequest(for: file) {
                RemoteImage(request, client: client, maxPixelSize: size)
            } else {
                FileIcon(systemImage: "film", caption: nil, name: nil)
            }
        case .audio:
            FileIcon(systemImage: "waveform", caption: nil, name: nil)
        case .text:
            FileIcon(systemImage: "doc.text", caption: Formatters.fileExtension(file.name), name: nil)
        case .pdf:
            FileIcon(systemImage: "doc.richtext", caption: nil, name: nil)
        case .other:
            FileIcon(systemImage: "doc", caption: Formatters.fileExtension(file.name), name: file.name)
        }
    }
}

/// Icon + extension (+ the name in 2 lines) for files that can't be displayed.
private struct FileIcon: View {
    let systemImage: String
    let caption: String?
    let name: String?

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.title)
                .foregroundStyle(.secondary)
            if let caption {
                Text(caption)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            if let name {
                Text(name)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(6)
    }
}

/// Top right badges: favorite, expiring. A password-protected file is marked by the lock in the middle of the cell, no second one here.
private struct FileBadges: View {
    let file: ZiplineFile

    private var symbols: [String] {
        var symbols: [String] = []
        if file.favorite == true { symbols.append("heart.fill") }
        if file.deletesAt != nil { symbols.append("clock") }
        return symbols
    }

    var body: some View {
        if !symbols.isEmpty {
            HStack(spacing: 3) {
                ForEach(symbols, id: \.self) { symbol in
                    Image(systemName: symbol)
                }
            }
            .font(.caption2)
            .foregroundStyle(.white)
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            // Solid dark background (not blur), so it stays readable on light images.
            .background(.black.opacity(0.5), in: .capsule)
            .padding(4)
        }
    }
}
