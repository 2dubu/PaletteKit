import CoreGraphics
import Foundation
import ImageIO

/// Decoded pixels ready to be read: 8-bit RGBA with premultiplied alpha, in
/// row order from the top, without row padding.
struct RasterImage: Sendable {
    let pixels: [UInt8]
    let width: Int
    let height: Int
    let gamut: RasterGamut
}

/// Decodes an ``ImageSource`` into a ``RasterImage`` no larger than requested.
struct ImageRasterizer: Sendable {
    /// Limits below this are raised to it, so a tiny limit cannot reduce an
    /// image to a handful of pixels.
    static let minimumEdgeLimit = 64

    /// - Parameters:
    ///   - maxEdge: The longest edge of the result in pixels, or `nil` to keep
    ///     the source resolution. An image is never enlarged.
    ///   - gamut: The color space to rasterize into, or `nil` to keep a
    ///     wide-gamut source in Display P3 and everything else in sRGB.
    func rasterize(_ source: ImageSource, maxEdge: Int?, gamut: RasterGamut? = nil) throws -> RasterImage {
        let edgeLimit = maxEdge.map { max($0, Self.minimumEdgeLimit) }
        switch source {
        case .cgImage(let image):
            return try draw(image, orientation: .up, edgeLimit: edgeLimit, gamut: gamut)
        case .data(let data):
            guard let imageSource = CGImageSourceCreateWithData(data as CFData, nil) else {
                throw PaletteError.decodingFailed(reason: "CGImageSource could not read Data.")
            }
            return try decode(imageSource, edgeLimit: edgeLimit, gamut: gamut)
        case .url(let url):
            guard let imageSource = CGImageSourceCreateWithURL(url as CFURL, nil) else {
                throw PaletteError.decodingFailed(reason: "CGImageSource could not read URL: \(url.path).")
            }
            return try decode(imageSource, edgeLimit: edgeLimit, gamut: gamut)
        }
    }

    /// Rasterizes an image that is already decoded and is displayed with the
    /// given orientation, as a `UIImage` is.
    func rasterize(
        _ image: CGImage,
        orientation: CGImagePropertyOrientation,
        maxEdge: Int?,
        gamut: RasterGamut? = nil
    ) throws -> RasterImage {
        let edgeLimit = maxEdge.map { max($0, Self.minimumEdgeLimit) }
        return try draw(image, orientation: orientation, edgeLimit: edgeLimit, gamut: gamut)
    }

    private func decode(
        _ imageSource: CGImageSource,
        edgeLimit: Int?,
        gamut: RasterGamut?
    ) throws -> RasterImage {
        guard CGImageSourceGetCount(imageSource) > 0 else { throw PaletteError.imageEmpty }
        let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [CFString: Any]
        let orientation = Self.orientation(in: properties)

        var decodeOptions: [CFString: Any] = [:]
        if let edgeLimit,
           let pixelWidth = properties?[kCGImagePropertyPixelWidth] as? Int,
           let pixelHeight = properties?[kCGImagePropertyPixelHeight] as? Int,
           max(pixelWidth, pixelHeight) > edgeLimit {
            let swapsAxes = Self.swapsAxes(orientation)
            let aspectRatio = swapsAxes
                ? Double(pixelHeight) / Double(pixelWidth)
                : Double(pixelWidth) / Double(pixelHeight)
            if let thumbnail = Self.embeddedThumbnail(in: imageSource, edgeLimit: edgeLimit, aspectRatio: aspectRatio) {
                return try draw(thumbnail, orientation: .up, edgeLimit: edgeLimit, gamut: gamut)
            }
            // Decoding at a fraction of the size is far cheaper than decoding
            // everything, and for HEIC cheaper than asking ImageIO for a small
            // thumbnail. The draw below does the rest of the reduction, so
            // the fraction leaves at least twice the final size to work with.
            let longestEdge = max(pixelWidth, pixelHeight)
            if let factor = [8, 4, 2].first(where: { longestEdge / $0 >= edgeLimit * 2 }) {
                decodeOptions[kCGImageSourceSubsampleFactor] = factor
            }
        }

        guard let image = CGImageSourceCreateImageAtIndex(imageSource, 0, decodeOptions as CFDictionary) else {
            throw PaletteError.decodingFailed(reason: "CGImageSource could not decode image.")
        }
        return try draw(image, orientation: orientation, edgeLimit: edgeLimit, gamut: gamut)
    }

    /// The thumbnail a camera stored inside a HEIC file, already oriented,
    /// when it can stand in for the image.
    ///
    /// iPhone photos carry one of 320 pixels, which reads in a twentieth of
    /// the time the photo itself takes. It is used only when it is at least as
    /// large as the limit and has the image's shape, which rules out small or
    /// letterboxed previews.
    static func embeddedThumbnail(
        in imageSource: CGImageSource,
        edgeLimit: Int,
        aspectRatio: Double
    ) -> CGImage? {
        // Only HEIF containers are asked. For JPEG, PNG and TIFF, ImageIO
        // answers the same request by decoding the whole image, which is the
        // cost this path exists to avoid.
        guard let type = CGImageSourceGetType(imageSource) as String?,
              type == "public.heic" || type == "public.heif"
        else { return nil }

        // Without a size or a "create from image" option, ImageIO returns
        // only a thumbnail that is already in the file.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, options as CFDictionary),
              max(thumbnail.width, thumbnail.height) >= edgeLimit,
              thumbnail.height > 0
        else { return nil }
        let thumbnailRatio = Double(thumbnail.width) / Double(thumbnail.height)
        guard abs(thumbnailRatio - aspectRatio) <= aspectRatio * 0.02 else { return nil }
        return thumbnail
    }

    private static func orientation(in properties: [CFString: Any]?) -> CGImagePropertyOrientation {
        guard let rawValue = properties?[kCGImagePropertyOrientation] as? UInt32,
              let orientation = CGImagePropertyOrientation(rawValue: rawValue)
        else { return .up }
        return orientation
    }

    private static func swapsAxes(_ orientation: CGImagePropertyOrientation) -> Bool {
        switch orientation {
        case .left, .leftMirrored, .right, .rightMirrored: return true
        default: return false
        }
    }

    /// Scales, orients, and converts the image in one draw.
    private func draw(
        _ image: CGImage,
        orientation: CGImagePropertyOrientation,
        edgeLimit: Int?,
        gamut requestedGamut: RasterGamut?
    ) throws -> RasterImage {
        guard image.width > 0, image.height > 0 else { throw PaletteError.imageEmpty }

        let swapsAxes = Self.swapsAxes(orientation)
        let orientedWidth = swapsAxes ? image.height : image.width
        let orientedHeight = swapsAxes ? image.width : image.height

        var scale = 1.0
        if let edgeLimit, max(orientedWidth, orientedHeight) > edgeLimit {
            scale = Double(edgeLimit) / Double(max(orientedWidth, orientedHeight))
        }
        let width = max(1, Int((Double(orientedWidth) * scale).rounded()))
        let height = max(1, Int((Double(orientedHeight) * scale).rounded()))

        // A wide-gamut source is drawn into Display P3 so its colors survive
        // until they are converted to OKLab; everything else fits in sRGB.
        let gamut = requestedGamut ?? (image.colorSpace?.isWideGamutRGB == true ? .displayP3 : .sRGB)
        let colorSpace = CGColorSpace(name: gamut == .displayP3 ? CGColorSpace.displayP3 : CGColorSpace.sRGB)!
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) else { return false }
            context.interpolationQuality = .high
            context.concatenate(Self.transform(for: orientation, width: CGFloat(width), height: CGFloat(height)))
            let drawWidth = swapsAxes ? height : width
            let drawHeight = swapsAxes ? width : height
            context.draw(image, in: CGRect(x: 0, y: 0, width: drawWidth, height: drawHeight))
            return true
        }
        guard drawn else {
            throw PaletteError.decodingFailed(reason: "Could not rasterize into an 8-bit RGBA context.")
        }
        return RasterImage(pixels: pixels, width: width, height: height, gamut: gamut)
    }

    /// Maps the stored image, drawn at the origin, onto an upright canvas of
    /// the given size. Core Graphics contexts have their origin at the bottom
    /// left, so "up" here is the positive y direction.
    private static func transform(
        for orientation: CGImagePropertyOrientation,
        width: CGFloat,
        height: CGFloat
    ) -> CGAffineTransform {
        switch orientation {
        case .up:
            return .identity
        case .upMirrored:
            return CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: width, ty: 0)
        case .down:
            return CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: width, ty: height)
        case .downMirrored:
            return CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: height)
        case .leftMirrored:
            return CGAffineTransform(a: 0, b: -1, c: -1, d: 0, tx: width, ty: height)
        case .right:
            return CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: height)
        case .rightMirrored:
            return CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0)
        case .left:
            return CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: width, ty: 0)
        }
    }
}
