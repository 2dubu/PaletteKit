#if canImport(SwiftUI)
import SwiftUI

extension PaletteColor: ShapeStyle {
    public func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        Color.Resolved(
            colorSpace: .sRGB,
            red: Float(rgb.red) / 255,
            green: Float(rgb.green) / 255,
            blue: Float(rgb.blue) / 255,
            opacity: 1
        )
    }
}
#endif
