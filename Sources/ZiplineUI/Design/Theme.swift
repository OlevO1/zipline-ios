import SwiftUI

/// Design tokens. The UI is a solid system style; glass appears only on the system bars,
/// the "+" button and the viewer's controls.
public enum Theme {
    /// Spacing between grid cells (as in the Photos app).
    public static let gridSpacing: CGFloat = 2
    /// Minimum grid cell width: gives 3 columns on an iPhone in portrait, more in landscape and on iPad.
    public static let gridMinimumCellWidth: CGFloat = 110
    public static let cardCornerRadius: CGFloat = 14
    public static let spacing: CGFloat = 16
    public static let smallSpacing: CGFloat = 8

    /// Solid background of cards and banners.
    public static var cardBackground: Color { Color(uiColor: .secondarySystemGroupedBackground) }
    /// Screen background under the cards.
    public static var groupedBackground: Color { Color(uiColor: .systemGroupedBackground) }
    /// Thumbnail placeholder and chip background.
    public static var placeholderBackground: Color { Color(uiColor: .secondarySystemFill) }

    /// The app's tint, a soft periwinkle, for tinted text and glyphs. At least 4.5:1 on the list and sheet backgrounds in both appearances.
    public static var accent: Color { Color(uiColor: accentUIColor) }
    /// `accent` for UIKit (the window tint).
    public static var accentUIColor: UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? UIColor(color(hex: "#848EF9")) : UIColor(accentFill) }
    }
    /// The accent as a fill under white text or glyphs (5:1), the same in both appearances.
    public static var accentFill: Color { color(hex: "#5560E0") }

    /// How many columns fit in the given width with the (Dynamic Type-scaled) minimum cell width.
    public static func gridColumnCount(width: CGFloat, minimumCellWidth: CGFloat) -> Int {
        max(1, Int((width + gridSpacing) / (minimumCellWidth + gridSpacing)))
    }

    /// The cell's side length with `columns` columns.
    public static func gridCellSize(width: CGFloat, columns: Int) -> CGFloat {
        max(0, (width - gridSpacing * CGFloat(columns - 1)) / CGFloat(columns))
    }

    /// The tags' `#RRGGBB` color. Gray for an invalid value.
    public static func color(hex: String) -> Color {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return .gray }
        return Color(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

extension View {
    /// Prominent section headers. Apply once at each root (app, share extension).
    public func appStyle() -> some View {
        headerProminence(.increased)
    }
}
