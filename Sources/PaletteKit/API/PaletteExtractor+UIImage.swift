#if canImport(UIKit)
import CoreImage
import UIKit

extension PaletteExtractor {
    /// Extracts a palette of representative colors from a `UIImage`.
    ///
    /// The image is read with its orientation applied. A tint color or a
    /// symbol configuration is not applied; to read the colors a tinted image
    /// or an SF Symbol shows, draw it with `UIGraphicsImageRenderer` first.
    /// See ``palette(from:configuration:)-(ImageSource,_)`` for how colors are chosen.
    @_disfavoredOverload
    public func palette(
        from image: UIImage,
        configuration: Configuration = .init()
    ) async throws -> Palette {
        try analyze(image, configuration: configuration).palette(colorCount: configuration.maximumColorCount)
    }

    /// Extracts the single most common color of a `UIImage`.
    @_disfavoredOverload
    public func dominantColor(
        from image: UIImage,
        configuration: Configuration = .init()
    ) async throws -> PaletteColor {
        let palette = try await palette(from: image, configuration: configuration)
        guard let dominant = palette.dominant else { throw PaletteError.allPixelsFiltered }
        return dominant
    }

    /// Extracts a color for each of six roles from a `UIImage`.
    @_disfavoredOverload
    public func swatches(
        from image: UIImage,
        configuration: Configuration = .init()
    ) async throws -> SwatchMap {
        try analyze(image, configuration: configuration).swatches()
    }

    /// Extracts a palette and swatches from a `UIImage` while reading it once.
    @_disfavoredOverload
    public func paletteAndSwatches(
        from image: UIImage,
        configuration: Configuration = .init()
    ) async throws -> (palette: Palette, swatches: SwatchMap) {
        let analysis = try analyze(image, configuration: configuration)
        return (analysis.palette(colorCount: configuration.maximumColorCount), analysis.swatches())
    }

    private func analyze(_ image: UIImage, configuration: Configuration) throws -> ColorAnalysis {
        try analyze(configuration: configuration) { edgeLimit in
            try image.rasterize(maxEdge: edgeLimit)
        }
    }
}

extension UIImage {
    /// Reads the image's pixels with its orientation applied, reduced so that
    /// the longest edge is at most `maxEdge`.
    ///
    /// `UIImage.cgImage` alone leaves the orientation out, which turns a
    /// photo taken in portrait on its side.
    func rasterize(maxEdge: Int?, gamut: RasterGamut? = nil) throws -> RasterImage {
        let bitmap: CGImage
        if let cgImage {
            bitmap = cgImage
        } else if let ciImage {
            // An image created from a `CIImage` has no bitmap until it is rendered.
            bitmap = try CoreImageRenderer.render(ciImage, maxEdge: maxEdge)
        } else {
            throw PaletteError.imageEmpty
        }
        return try ImageRasterizer().rasterize(
            bitmap,
            orientation: CGImagePropertyOrientation(imageOrientation),
            maxEdge: maxEdge,
            gamut: gamut
        )
    }
}

/// Renders the `CIImage` behind a `UIImage` into a bitmap.
private enum CoreImageRenderer {
    /// Creating a `CIContext` is expensive, so every render shares one.
    nonisolated(unsafe) static let context = CIContext(options: [.useSoftwareRenderer: false])

    static func render(_ image: CIImage, maxEdge: Int?) throws -> CGImage {
        let extent = image.extent
        guard !extent.isInfinite else {
            throw PaletteError.decodingFailed(reason: "The UIImage's CIImage has no finite size to read.")
        }
        guard !extent.isEmpty else { throw PaletteError.imageEmpty }

        // Rendering at the reduced size avoids a full-resolution bitmap that
        // the rasterizer would only shrink again.
        var scaled = image
        let longestEdge = max(extent.width, extent.height)
        if let maxEdge {
            let edgeLimit = CGFloat(max(maxEdge, ImageRasterizer.minimumEdgeLimit))
            if longestEdge > edgeLimit {
                scaled = image.applyingFilter(
                    "CILanczosScaleTransform",
                    parameters: [
                        kCIInputScaleKey: edgeLimit / longestEdge,
                        kCIInputAspectRatioKey: 1,
                    ]
                )
            }
        }

        // An image whose color space is unknown, such as a filter output, is
        // rendered in Display P3 so that wide-gamut colors are not clipped.
        let fitsSRGB = image.colorSpace.map { !$0.isWideGamutRGB } ?? false
        let colorSpace = CGColorSpace(name: fitsSRGB ? CGColorSpace.sRGB : CGColorSpace.displayP3)!
        guard let rendered = context.createCGImage(
            scaled,
            from: scaled.extent.integral,
            format: .RGBA8,
            colorSpace: colorSpace
        ) else {
            throw PaletteError.decodingFailed(reason: "Core Image could not render the UIImage's CIImage.")
        }
        return rendered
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
