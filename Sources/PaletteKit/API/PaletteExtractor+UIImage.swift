#if canImport(UIKit)
import CoreImage
import UIKit

extension PaletteExtractor {
    /// Extracts a palette of representative colors from a `UIImage`.
    ///
    /// The image is read as it is displayed, with its orientation applied.
    /// See ``palette(from:configuration:)-(ImageSource,_)`` for how colors are chosen.
    public func palette(
        from image: UIImage,
        configuration: Configuration = .init()
    ) async throws -> Palette {
        try analyze(image, configuration: configuration).palette(colorCount: configuration.maximumColorCount)
    }

    /// Extracts the single most common color of a `UIImage`.
    public func dominantColor(
        from image: UIImage,
        configuration: Configuration = .init()
    ) async throws -> PaletteColor {
        let palette = try await palette(from: image, configuration: configuration)
        guard let dominant = palette.dominant else { throw PaletteError.allPixelsFiltered }
        return dominant
    }

    /// Extracts a color for each of six roles from a `UIImage`.
    public func swatches(
        from image: UIImage,
        configuration: Configuration = .init()
    ) async throws -> SwatchMap {
        try analyze(image, configuration: configuration).swatches()
    }

    /// Extracts a palette and swatches from a `UIImage` while reading it once.
    public func paletteAndSwatches(
        from image: UIImage,
        configuration: Configuration = .init()
    ) async throws -> (palette: Palette, swatches: SwatchMap) {
        let analysis = try analyze(image, configuration: configuration)
        return (analysis.palette(colorCount: configuration.maximumColorCount), analysis.swatches())
    }

    private func analyze(_ image: UIImage, configuration: Configuration) throws -> ColorAnalysis {
        let bitmap = try image.orientedBitmap()
        return try analyze(configuration: configuration) { edgeLimit in
            try ImageRasterizer().rasterize(bitmap.image, orientation: bitmap.orientation, maxEdge: edgeLimit)
        }
    }
}

extension UIImage {
    /// The pixels behind the image and the orientation they are displayed
    /// with.
    ///
    /// `UIImage.cgImage` alone leaves the orientation out, which turns a
    /// photo taken in portrait on its side.
    func orientedBitmap() throws -> (image: CGImage, orientation: CGImagePropertyOrientation) {
        let orientation = CGImagePropertyOrientation(imageOrientation)
        if let cgImage {
            return (cgImage, orientation)
        }
        // An image created from a `CIImage` has no bitmap until it is rendered.
        if let ciImage, let rendered = CIContext().createCGImage(ciImage, from: ciImage.extent) {
            return (rendered, orientation)
        }
        throw PaletteError.decodingFailed(reason: "The UIImage has no bitmap to read.")
    }
}

extension CGImagePropertyOrientation {
    /// The EXIF orientation that displays pixels the way `UIImage.Orientation` does.
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
#endif
