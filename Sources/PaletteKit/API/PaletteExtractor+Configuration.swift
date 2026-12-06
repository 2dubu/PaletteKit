import Foundation

/// What an extraction does when its filters reject every pixel.
public enum FallbackStrategy: Sendable, Hashable {
    /// Retries without the white filter, then without any filter.
    case relax

    /// Throws ``PaletteError/allPixelsFiltered``.
    case fail
}

extension PaletteExtractor {
    /// The settings for a ``PaletteExtractor`` call.
    ///
    /// The defaults suit photographs. Create a configuration and change only
    /// what you need:
    ///
    /// ```swift
    /// var configuration = PaletteExtractor.Configuration()
    /// configuration.maximumColorCount = 5
    /// let palette = try await extractor.palette(from: source, configuration: configuration)
    /// ```
    public struct Configuration: Sendable, Hashable {
        /// The largest number of colors to return, from 1 through 256.
        ///
        /// Fewer colors come back when the image does not hold that many
        /// distinct ones. Swatch extraction ignores this value.
        public var maximumColorCount: Int

        /// Whether near-white pixels are left out. See ``whiteThreshold``.
        public var ignoresWhite: Bool

        /// The channel value above which a pixel counts as white when all
        /// three of its channels exceed it.
        public var whiteThreshold: UInt8

        /// The lowest alpha a pixel needs to take part. Fully transparent
        /// pixels never take part.
        public var alphaThreshold: UInt8

        /// The lowest HSV saturation, from 0 through 1, a pixel needs to take
        /// part.
        public var minimumSaturation: Double

        /// What to do when the filters above reject every pixel.
        public var fallbackStrategy: FallbackStrategy

        /// The longest edge, in pixels, the image is reduced to before its
        /// pixels are read, or `nil` to read it at full resolution.
        ///
        /// Reducing the image bounds memory and time without changing the
        /// palette in any visible way, and most of the time saved is in
        /// decoding. The value must be positive. Values below 64 are raised
        /// to 64, and an image is never enlarged.
        ///
        /// A HEIC file that stores a thumbnail at least this large, as iPhone
        /// photos do, is read from that thumbnail, which is many times faster
        /// than decoding the photo. Use `nil` when the file's own thumbnail
        /// must not be trusted.
        public var maximumPixelSize: Int?

        /// Creates a configuration.
        ///
        /// - Parameters:
        ///   - maximumColorCount: The largest number of colors to return,
        ///     from 1 through 256.
        ///   - ignoresWhite: Whether near-white pixels are left out.
        ///   - whiteThreshold: The channel value above which a pixel counts
        ///     as white.
        ///   - alphaThreshold: The lowest alpha a pixel needs to take part.
        ///   - minimumSaturation: The lowest HSV saturation a pixel needs to
        ///     take part. Values outside 0 through 1 are clamped.
        ///   - fallbackStrategy: What to do when the filters reject every
        ///     pixel.
        ///   - maximumPixelSize: The longest edge the image is reduced to, or
        ///     `nil` to read it at full resolution.
        public init(
            maximumColorCount: Int = 10,
            ignoresWhite: Bool = true,
            whiteThreshold: UInt8 = 250,
            alphaThreshold: UInt8 = 125,
            minimumSaturation: Double = 0,
            fallbackStrategy: FallbackStrategy = .relax,
            maximumPixelSize: Int? = 256
        ) {
            self.maximumColorCount = maximumColorCount
            self.ignoresWhite = ignoresWhite
            self.whiteThreshold = whiteThreshold
            self.alphaThreshold = alphaThreshold
            self.minimumSaturation = min(max(minimumSaturation, 0), 1)
            self.fallbackStrategy = fallbackStrategy
            self.maximumPixelSize = maximumPixelSize
        }
    }
}
