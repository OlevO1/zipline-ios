import SwiftUI

extension Color {
    /// `#RRGGBB` from the sRGB components (out-of-range values are clamped). The reverse: `Theme.color(hex:)`.
    func hex(in environment: EnvironmentValues) -> String {
        let resolved = resolve(in: environment)
        return [resolved.red, resolved.green, resolved.blue].reduce(into: "#") { hex, component in
            let byte = Int((min(max(component, 0), 1) * 255).rounded())
            hex += (byte < 16 ? "0" : "") + String(byte, radix: 16, uppercase: true)
        }
    }
}
