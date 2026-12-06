import Foundation

/// A single color extracted from an image, including its population within the
/// source palette and common presentation helpers.
///
/// Equality and hashing include `rgb`, `population`, and `proportion`. Compare
/// ``rgb`` when only the displayed color should determine identity.
public struct PaletteColor: Hashable, Sendable {
    /// The raw 8-bit RGB channels.
    public let rgb: RGB
    /// How many pixels from the source image contributed to this color.
    ///
    /// Units are relative — the exact count is meaningful only compared to
    /// other colors in the same ``Palette``. Use ``proportion`` for the
    /// normalized share.
    public let population: Int
    /// Share of the total palette population, in `0...1`.
    public let proportion: Double

    /// Creates a color from its sRGB channels.
    ///
    /// - Parameters:
    ///   - rgb: The sRGB channels.
    ///   - population: The number of pixels the color stands for.
    ///   - proportion: The color's share of its palette, from 0 through 1.
    public init(rgb: RGB, population: Int = 0, proportion: Double = 0) {
        self.rgb = rgb
        self.population = population
        self.proportion = proportion
    }

    /// Creates a color from separate sRGB channel values.
    ///
    /// - Parameters:
    ///   - red: The red channel, from 0 through 255.
    ///   - green: The green channel, from 0 through 255.
    ///   - blue: The blue channel, from 0 through 255.
    ///   - population: The number of pixels the color stands for.
    ///   - proportion: The color's share of its palette, from 0 through 1.
    public init(red: UInt8, green: UInt8, blue: UInt8, population: Int = 0, proportion: Double = 0) {
        self.init(rgb: RGB(red: red, green: green, blue: blue), population: population, proportion: proportion)
    }
}

extension PaletteColor {
    /// The color as a lowercase hexadecimal string such as `#1a2b3c`.
    public var hex: String {
        String(format: "#%02x%02x%02x", rgb.red, rgb.green, rgb.blue)
    }

    /// The color in the HSL model.
    public var hsl: HSL {
        Self.rgbToHSL(rgb)
    }

    /// The color in OKLCH, where equal steps look about equally different.
    public var oklch: OKLCH {
        OKLab.lch(from: OKLab.lab(from: rgb))
    }

    /// The WCAG relative luminance, from 0 for black through 1 for white.
    public var luminance: Double {
        Self.relativeLuminance(rgb)
    }

    /// A Boolean value that indicates whether white text contrasts with
    /// this color at least as well as black text does.
    public var isDark: Bool {
        luminance <= 0.179
    }

    /// A Boolean value that indicates whether black text contrasts with
    /// this color better than white text does.
    public var isLight: Bool {
        !isDark
    }

    /// Black or white, whichever has the higher contrast ratio against this
    /// color.
    public var textColor: PaletteColor {
        isDark ? .white : .black
    }

    /// The WCAG contrast ratios of a color against white and black.
    public struct Contrast: Hashable, Sendable {
        /// The contrast ratio against white, from 1 through 21, rounded to
        /// two decimal places.
        public var white: Double
        /// The contrast ratio against black, from 1 through 21, rounded to
        /// two decimal places.
        public var black: Double
        /// Black or white, whichever has the higher ratio.
        public var foreground: PaletteColor
    }

    /// The contrast ratios of this color against white and black.
    ///
    /// WCAG asks for at least 4.5 for body text and 3 for large text.
    public var contrast: Contrast {
        let lum = luminance
        let white = Self.contrastRatio(lum, 1)
        let black = Self.contrastRatio(lum, 0)
        return Contrast(
            white: (white * 100).rounded() / 100,
            black: (black * 100).rounded() / 100,
            foreground: textColor
        )
    }
}

extension PaletteColor {
    /// White, with no population.
    public static let white = PaletteColor(red: 255, green: 255, blue: 255)
    /// Black, with no population.
    public static let black = PaletteColor(red: 0, green: 0, blue: 0)
}

extension PaletteColor {
    /// A CSS color notation.
    public enum CSSFormat: Sendable {
        /// `rgb(26, 43, 60)`.
        case rgb
        /// `hsl(210, 40%, 17%)`.
        case hsl
        /// `oklch(0.283 0.039 249.3)`.
        case oklch
    }

    /// The color as a CSS color value.
    public func css(_ format: CSSFormat = .rgb) -> String {
        switch format {
        case .rgb:
            return "rgb(\(rgb.red), \(rgb.green), \(rgb.blue))"
        case .hsl:
            let value = hsl
            return "hsl(\(value.hue), \(value.saturation)%, \(value.lightness)%)"
        case .oklch:
            let value = oklch
            let l = String(format: "%.3f", value.lightness)
            let c = String(format: "%.3f", value.chroma)
            let h = String(format: "%.1f", value.hue)
            return "oklch(\(l) \(c) \(h))"
        }
    }
}

extension PaletteColor {
    static func rgbToHSL(_ color: RGB) -> HSL {
        let r = Double(color.red) / 255
        let g = Double(color.green) / 255
        let b = Double(color.blue) / 255
        let maxChannel = max(r, g, b)
        let minChannel = min(r, g, b)
        let l = (maxChannel + minChannel) / 2
        var h = 0.0
        var s = 0.0

        if maxChannel != minChannel {
            let delta = maxChannel - minChannel
            s = l > 0.5 ? delta / (2 - maxChannel - minChannel) : delta / (maxChannel + minChannel)
            switch maxChannel {
            case r:
                h = ((g - b) / delta + (g < b ? 6 : 0)) / 6
            case g:
                h = ((b - r) / delta + 2) / 6
            default:
                h = ((r - g) / delta + 4) / 6
            }
        }

        return HSL(
            hue: Int((h * 360).rounded()),
            saturation: Int((s * 100).rounded()),
            lightness: Int((l * 100).rounded())
        )
    }

    static func relativeLuminance(_ color: RGB) -> Double {
        func toLinear(_ channel: UInt8) -> Double {
            let s = Double(channel) / 255
            return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * toLinear(color.red)
            + 0.7152 * toLinear(color.green)
            + 0.0722 * toLinear(color.blue)
    }

    static func contrastRatio(_ l1: Double, _ l2: Double) -> Double {
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }
}
