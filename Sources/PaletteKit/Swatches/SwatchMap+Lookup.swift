#if canImport(SwiftUI)
import Foundation

extension SwatchMap {
    /// The selected role's swatch color, or `fallback` if the role is
    /// absent from this map.
    public func color(for role: SwatchRole, fallback: PaletteColor) -> PaletteColor {
        self[role]?.color ?? fallback
    }

    /// The text color for the selected role's swatch, or `fallback` if the
    /// role is absent from this map.
    public func textColor(for role: SwatchRole, fallback: PaletteColor) -> PaletteColor {
        self[role]?.textColor ?? fallback
    }
}

extension Optional where Wrapped == SwatchMap {
    /// The selected role's swatch color, or `fallback` if the map or
    /// role is absent.
    public func color(for role: SwatchRole, fallback: PaletteColor) -> PaletteColor {
        self?[role]?.color ?? fallback
    }

    /// The text color for the selected role's swatch, or `fallback` if the
    /// map or role is absent.
    public func textColor(for role: SwatchRole, fallback: PaletteColor) -> PaletteColor {
        self?[role]?.textColor ?? fallback
    }
}
#endif
