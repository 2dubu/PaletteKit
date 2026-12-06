import Foundation

public enum PaletteError: Error, Sendable, Equatable {
    /// The image could not be read or decoded.
    case decodingFailed(reason: String)

    /// The image has no frames or no pixels.
    case imageEmpty

    /// No pixel passed the filters, or every pixel is fully transparent.
    case allPixelsFiltered

    /// An option holds a value outside its documented range.
    case invalidOptions(reason: String)
}

extension PaletteError: CustomStringConvertible {
    public var description: String {
        switch self {
        case .decodingFailed(let reason):
            return "Failed to decode image: \(reason)"
        case .imageEmpty:
            return "Image has no pixels to read."
        case .allPixelsFiltered:
            return "All pixels were removed by filters (ignoreWhite, alpha, minSaturation)."
        case .invalidOptions(let reason):
            return "Invalid extraction options: \(reason)"
        }
    }
}
