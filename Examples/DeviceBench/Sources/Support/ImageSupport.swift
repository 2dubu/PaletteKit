import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The encodings every test image is generated in.
enum ImageEncoding: String, CaseIterable, Sendable {
    case jpeg
    case heic

    var typeIdentifier: String {
        switch self {
        case .jpeg: UTType.jpeg.identifier
        case .heic: UTType.heic.identifier
        }
    }
}

/// Core Graphics and ImageIO helpers that prepare inputs outside of timed regions.
enum ImageSupport {
    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    /// Returns the largest size with the given aspect ratio whose pixel count stays within `pixelBudget`.
    static func size(aspectWidth: Int, aspectHeight: Int, pixelBudget: Int) -> (width: Int, height: Int) {
        let aspect = Double(aspectWidth) / Double(aspectHeight)
        let height = max(1, Int((Double(pixelBudget) / aspect).squareRoot()))
        var width = max(1, Int((Double(height) * aspect).rounded()))
        // Rounding the width can step over the budget by a fraction of one row.
        while width > 1, width * height > pixelBudget {
            width -= 1
        }
        return (width, height)
    }

    /// Returns the color space a bitmap context should use to hold `image` without converting its colors.
    ///
    /// Images that are not RGB, or whose color space cannot be a drawing destination, fall back to sRGB.
    static func bitmapColorSpace(for image: CGImage) -> CGColorSpace {
        guard let colorSpace = image.colorSpace, colorSpace.model == .rgb, colorSpace.supportsOutput else {
            return sRGB
        }
        return colorSpace
    }

    static func colorSpaceName(of image: CGImage) -> String {
        (image.colorSpace?.name as String?) ?? "unnamed"
    }

    /// Redraws `image` at exactly `width` x `height` as opaque 8-bit RGB.
    static func scaled(_ image: CGImage, width: Int, height: Int) throws -> CGImage {
        guard
            let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: bitmapColorSpace(for: image),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            )
        else {
            throw BenchError("Could not create a \(width)x\(height) bitmap context.")
        }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let result = context.makeImage() else {
            throw BenchError("Could not read back the \(width)x\(height) bitmap context.")
        }
        return result
    }

    /// Returns the pixel size of the image at `url` after its EXIF orientation is applied.
    static func orientedSize(at url: URL) -> (width: Int, height: Int)? {
        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            CGImageSourceGetCount(source) > 0,
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int,
            width > 0,
            height > 0
        else {
            return nil
        }
        // Orientations 5 through 8 rotate the image by a quarter turn.
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        return orientation >= 5 ? (height, width) : (width, height)
    }

    /// Decodes the image at `url` upright, with its longest edge reduced to `maxPixelSize` when it is larger.
    static func loadImage(at url: URL, maxPixelSize: Int) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else {
            throw BenchError("ImageIO could not decode \(url.lastPathComponent).")
        }
        return image
    }

    /// Encodes `image` with ImageIO.
    static func encode(_ image: CGImage, as encoding: ImageEncoding, quality: Double) throws -> Data {
        let data = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(data, encoding.typeIdentifier as CFString, 1, nil)
        else {
            throw BenchError("ImageIO cannot encode \(encoding.rawValue) on this system.")
        }
        let properties = [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        CGImageDestinationAddImage(destination, image, properties)
        guard CGImageDestinationFinalize(destination) else {
            throw BenchError("ImageIO failed to encode a \(image.width)x\(image.height) \(encoding.rawValue) image.")
        }
        return data as Data
    }
}
