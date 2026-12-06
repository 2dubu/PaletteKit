import Foundation

/// A color as three 8-bit sRGB channels.
public struct RGB: Hashable, Sendable {
    /// The red channel, from 0 through 255.
    public var red: UInt8

    /// The green channel, from 0 through 255.
    public var green: UInt8

    /// The blue channel, from 0 through 255.
    public var blue: UInt8

    /// Creates a color from its sRGB channels.
    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }
}

/// A color in the HSL model, in the whole-number units CSS uses.
public struct HSL: Hashable, Sendable {
    /// The hue angle in degrees, from 0 through 360.
    public var hue: Int

    /// The saturation as a percentage, from 0 through 100.
    public var saturation: Int

    /// The lightness as a percentage, from 0 through 100.
    public var lightness: Int

    /// Creates a color from its HSL components.
    public init(hue: Int, saturation: Int, lightness: Int) {
        self.hue = hue
        self.saturation = saturation
        self.lightness = lightness
    }
}

/// A color in OKLCH, the polar form of the OKLab perceptual color space.
public struct OKLCH: Hashable, Sendable {
    /// The perceived lightness, from 0 for black through 1 for white.
    public var lightness: Double

    /// The colorfulness, from 0 for a gray upward. sRGB colors stay below
    /// about 0.33.
    public var chroma: Double

    /// The hue angle in degrees, from 0 up to 360.
    public var hue: Double

    /// Creates a color from its OKLCH components.
    public init(lightness: Double, chroma: Double, hue: Double) {
        self.lightness = lightness
        self.chroma = chroma
        self.hue = hue
    }
}
