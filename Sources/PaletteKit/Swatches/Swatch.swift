import Foundation

/// A part a color can play in an interface, defined by how light and how
/// colorful it is.
///
/// The names follow Android's Palette. ``SwatchClassifier`` judges lightness
/// and chroma in OKLCH.
public enum SwatchRole: String, Sendable, Hashable, CaseIterable {
    /// A colorful color of medium lightness.
    case vibrant
    /// A subdued color of medium lightness.
    case muted
    /// A colorful dark color.
    case darkVibrant
    /// A subdued dark color.
    case darkMuted
    /// A colorful light color.
    case lightVibrant
    /// A subdued light color.
    case lightMuted
}

/// A color chosen for a role, with a text color that reads on it.
public struct Swatch: Sendable, Hashable {
    /// The color.
    public let color: PaletteColor
    /// The role the color was chosen for.
    public let role: SwatchRole

    /// Black or white, whichever reads better on ``color``.
    public var textColor: PaletteColor { color.textColor }
}

/// The swatches found in an image, one for each role that some color fits.
///
/// A role is `nil` when no color in the image is light, dark, or colorful
/// enough for it, so a gray image has no vibrant swatches. Use
/// ``color(for:fallback:)`` and ``textColor(for:fallback:)`` to read a role
/// with a color to fall back on.
public struct SwatchMap: Sendable, Hashable {
    /// A colorful color of medium lightness.
    public let vibrant: Swatch?
    /// A subdued color of medium lightness.
    public let muted: Swatch?
    /// A colorful dark color.
    public let darkVibrant: Swatch?
    /// A subdued dark color.
    public let darkMuted: Swatch?
    /// A colorful light color.
    public let lightVibrant: Swatch?
    /// A subdued light color.
    public let lightMuted: Swatch?

    /// Creates a map from the swatches you have. Roles left out are `nil`.
    public init(
        vibrant: Swatch? = nil,
        muted: Swatch? = nil,
        darkVibrant: Swatch? = nil,
        darkMuted: Swatch? = nil,
        lightVibrant: Swatch? = nil,
        lightMuted: Swatch? = nil
    ) {
        self.vibrant = vibrant
        self.muted = muted
        self.darkVibrant = darkVibrant
        self.darkMuted = darkMuted
        self.lightVibrant = lightVibrant
        self.lightMuted = lightMuted
    }

    /// The swatch for a role, or `nil` when the image has no color that fits.
    public subscript(role: SwatchRole) -> Swatch? {
        switch role {
        case .vibrant: return vibrant
        case .muted: return muted
        case .darkVibrant: return darkVibrant
        case .darkMuted: return darkMuted
        case .lightVibrant: return lightVibrant
        case .lightMuted: return lightMuted
        }
    }
}
