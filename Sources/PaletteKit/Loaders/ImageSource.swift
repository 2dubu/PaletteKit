import CoreGraphics
import Foundation

/// An image for ``PaletteExtractor`` or ``ThumbnailMesh`` to read.
///
/// Use ``cgImage(_:)`` for an image that is already decoded, ``data(_:)`` for
/// encoded bytes, and ``url(_:)`` for an image file on disk. PaletteKit does
/// not perform HTTP networking; download a remote image with your networking
/// layer and pass the resulting `Data`.
public enum ImageSource: Sendable {
    /// An image that is already decoded as a Core Graphics image.
    case cgImage(CGImage)

    /// Encoded image bytes that ImageIO can decode.
    case data(Data)

    /// The URL of an image file that ImageIO can read.
    case url(URL)
}
