import Foundation

/// What an extraction does when its filters reject every pixel.
public enum FallbackStrategy: Sendable, Hashable {
    /// Retries without the white filter, then without any filter.
    case relax

    /// Throws ``PaletteError/allPixelsFiltered``.
    case fail
}

/// How far an image is reduced before its pixels are read.
///
/// Reducing the image bounds memory and time without changing the palette in
/// any visible way, and most of the time saved is in decoding.
public enum Downsample: Sendable, Hashable {
    /// Reads the image at its full resolution.
    case disabled

    /// Reduces the image so its longest edge is at most this many pixels.
    ///
    /// The limit must be positive. Limits below 64 are raised to 64, and an
    /// image is never enlarged.
    ///
    /// A HEIC file that stores a thumbnail at least this large, as iPhone
    /// photos do, is read from that thumbnail, which is many times faster
    /// than decoding the photo. Use ``disabled`` when the file's own
    /// thumbnail must not be trusted.
    case maxEdge(Int)

    /// A longest edge of 256 pixels.
    public static let `default` = Downsample.maxEdge(256)
}

/// Tunable parameters for ``PaletteExtractor`` calls.
public struct ExtractionOptions: Sendable, Hashable {
    /// The largest number of colors to return, from 1 through 256.
    ///
    /// Fewer colors come back when the image does not hold that many distinct
    /// ones. Swatch extraction ignores this value.
    public var colorCount: Int

    /// Whether near-white pixels are left out. See ``whiteThreshold``.
    public var ignoreWhite: Bool

    /// The channel value above which a pixel counts as white when all three of
    /// its channels exceed it.
    public var whiteThreshold: UInt8

    /// The lowest alpha a pixel needs to take part. Fully transparent pixels
    /// never take part.
    public var alphaThreshold: UInt8

    /// The lowest HSV saturation, from 0 through 1, a pixel needs to take part.
    public var minSaturation: Double

    /// What to do when the filters above reject every pixel.
    public var fallbackStrategy: FallbackStrategy

    /// How far the image is reduced before its pixels are read.
    public var downsample: Downsample

    public init(
        colorCount: Int = 10,
        ignoreWhite: Bool = true,
        whiteThreshold: UInt8 = 250,
        alphaThreshold: UInt8 = 125,
        minSaturation: Double = 0,
        fallbackStrategy: FallbackStrategy = .relax,
        downsample: Downsample = .default
    ) {
        self.colorCount = colorCount
        self.ignoreWhite = ignoreWhite
        self.whiteThreshold = whiteThreshold
        self.alphaThreshold = alphaThreshold
        self.minSaturation = min(max(minSaturation, 0), 1)
        self.fallbackStrategy = fallbackStrategy
        self.downsample = downsample
    }
}
