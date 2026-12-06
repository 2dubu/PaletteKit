import Foundation

/// An error thrown while extracting colors from an image or fitting an
/// ``ThumbnailMesh`` to it.
public enum PaletteError: Error, Sendable, Equatable {
    /// The image could not be read or decoded.
    case decodingFailed(reason: String)

    /// The image has no frames or no pixels.
    case imageEmpty

    /// No pixel passed the filters, or every pixel is fully transparent.
    case allPixelsFiltered

    /// A configuration value or an argument is outside its documented range.
    case invalidConfiguration(reason: String)
}

extension PaletteError: CustomStringConvertible {
    public var description: String {
        switch self {
        case .decodingFailed(let reason):
            return "Failed to decode image: \(reason)"
        case .imageEmpty:
            return "Image has no pixels to read."
        case .allPixelsFiltered:
            return "All pixels were removed by filters (ignoresWhite, alphaThreshold, minimumSaturation)."
        case .invalidConfiguration(let reason):
            return "Invalid configuration: \(reason)"
        }
    }
}
