import SwiftUI

extension UIImage {
    /// `data:image/png;base64,…` → image (avatar, TOTP QR code).
    convenience init?(dataURL: String) {
        guard let comma = dataURL.firstIndex(of: ","),
              let data = Data(base64Encoded: String(dataURL[dataURL.index(after: comma)...]),
                              options: .ignoreUnknownCharacters) else { return nil }
        self.init(data: data)
    }

    /// 256×256 aspect-fill cropped JPEG (0.8) as a data URL.
    func avatarDataURL(side: CGFloat = 256) -> String? {
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = max(side / size.width, side / size.height)
        let scaled = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let jpeg = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
            .jpegData(withCompressionQuality: 0.8) { _ in
                draw(in: CGRect(x: (side - scaled.width) / 2, y: (side - scaled.height) / 2,
                                width: scaled.width, height: scaled.height))
            }
        return "data:image/jpeg;base64,\(jpeg.base64EncodedString())"
    }
}
