import Foundation

/// Number of distinct palette colors used along a gradient graphic.
///
/// Shared by ``PaletteGraphic`` and ``AnimatedPaletteGraphic``. Colors are taken
/// from the palette in population order (most prominent first).
public enum ColorCount: Int, CaseIterable, Identifiable, Sendable {
    /// Two colors.
    case two = 2
    /// Three colors.
    case three = 3
    /// Four colors.
    case four = 4
    /// Five colors.
    case five = 5

    /// The number of colors, which identifies the case.
    public var id: Int { rawValue }
}
