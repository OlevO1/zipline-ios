import SwiftUI

/// Circular avatar from the server's data URL; a system icon if there is none.
struct AvatarView: View {
    let dataURL: String?
    let size: CGFloat

    var body: some View {
        if let dataURL, let image = UIImage(dataURL: dataURL) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(.circle)
                .accessibilityHidden(true)
        } else {
            Image(systemName: "person.crop.circle.fill")
                .resizable()
                .frame(width: size, height: size)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
    }
}
