import Foundation

/// The colors extracted from an image, ordered from the most common to the
/// least.
///
/// ``PaletteExtractor/palette(from:configuration:)-(ImageSource,_)`` returns a palette. Read
/// ``dominant`` for the most common color, or iterate the palette like any
/// `Collection` of ``PaletteColor``.
public struct Palette: Sendable, Hashable {
    /// The colors, ordered by population with the largest first.
    public let colors: [PaletteColor]

    /// Creates a palette from colors you already have.
    ///
    /// The colors keep the order they are given in, so put the most
    /// prominent color first.
    public init(colors: [PaletteColor]) {
        self.colors = colors
    }

    /// The most common color, or `nil` when the palette is empty.
    public var dominant: PaletteColor? {
        colors.first
    }

    /// A Boolean value that indicates whether the palette has no colors.
    public var isEmpty: Bool {
        colors.isEmpty
    }

    /// The number of colors in the palette.
    public var count: Int {
        colors.count
    }
}

extension Palette: Collection {
    public typealias Index = Int
    public typealias Element = PaletteColor

    public var startIndex: Int { colors.startIndex }
    public var endIndex: Int { colors.endIndex }
    public subscript(position: Int) -> PaletteColor { colors[position] }
    public func index(after i: Int) -> Int { colors.index(after: i) }
}
