import Foundation

/// A sorted collection of ``PaletteColor`` values returned by
/// ``PaletteExtractor/palette(from:options:)``.
///
/// Colors are ordered by population (most representative first). Use
/// ``dominant`` for the most prominent color, or iterate like any
/// `Collection` of ``PaletteColor``.
public struct Palette: Sendable, Hashable {
    public let colors: [PaletteColor]

    public init(colors: [PaletteColor]) {
        self.colors = colors
    }

    public var dominant: PaletteColor? {
        colors.first
    }

    public var isEmpty: Bool {
        colors.isEmpty
    }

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
