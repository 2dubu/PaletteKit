import CoreGraphics
import Foundation
import ImageIO

/// Compares ImageIO decode strategies on the encoded test images: thumbnails at several sizes,
/// with and without `kCGImageSourceSubsampleFactor`, against a full decode.
struct DecodeExperiment: Experiment {
    let name = "decode"
    let summary = "ImageIO decode strategies"

    private static let runs = 5

    private struct Strategy: Sendable {
        let name: String
        /// The thumbnail size limit, or `nil` to decode the whole image with `CGImageSourceCreateImageAtIndex`.
        let maxPixelSize: Int?
        let subsampleFactor: Int?
    }

    private static let strategies: [Strategy] = {
        let factors = [2, 4, 8]
        var strategies: [Strategy] = []
        for edge in [128, 256, 1000] {
            strategies.append(Strategy(name: "thumbnail-\(edge)", maxPixelSize: edge, subsampleFactor: nil))
            for factor in factors {
                strategies.append(
                    Strategy(name: "thumbnail-\(edge)-subsample-\(factor)", maxPixelSize: edge, subsampleFactor: factor)
                )
            }
        }
        strategies.append(Strategy(name: "full", maxPixelSize: nil, subsampleFactor: nil))
        // The subsample factor without a thumbnail shows what the option does on its own.
        for factor in factors {
            strategies.append(Strategy(name: "full-subsample-\(factor)", maxPixelSize: nil, subsampleFactor: factor))
        }
        return strategies
    }()

    private struct Record: Encodable, Sendable {
        let image: String
        let encoding: String
        let size: String
        let sourceWidth: Int
        let sourceHeight: Int
        let encodedBytes: Int
        let strategy: String
        let maxPixelSize: Int?
        let subsampleFactor: Int?
        let warmupRuns: Int
        let runs: Int
        let totalMs: TimingSummary
        /// Creating the image source and asking ImageIO for the image or thumbnail.
        let createMs: TimingSummary
        /// Drawing the result into a bitmap context, which forces any deferred decoding.
        let drawMs: TimingSummary
        let resultWidth: Int
        let resultHeight: Int
    }

    private struct Decoded {
        let createMilliseconds: Double
        let drawMilliseconds: Double
        let width: Int
        let height: Int
    }

    func run(_ context: BenchContext) async throws {
        let images = await context.images.encodedImages(reportingTo: context)
        guard !images.isEmpty else {
            throw BenchError("No test image could be generated.")
        }

        for (index, image) in images.enumerated() {
            context.progress("\(index + 1)/\(images.count) \(image.label)")
            let data: Data
            do {
                data = try image.load()
            } catch {
                await context.emitFailure(error, subject: subject(image, strategy: nil))
                continue
            }

            for strategy in Self.strategies {
                do {
                    _ = try Self.decode(data, strategy: strategy)
                    var create: [Double] = []
                    var draw: [Double] = []
                    var total: [Double] = []
                    var last: Decoded?
                    for _ in 0..<Self.runs {
                        let decoded = try Self.decode(data, strategy: strategy)
                        create.append(decoded.createMilliseconds)
                        draw.append(decoded.drawMilliseconds)
                        total.append(decoded.createMilliseconds + decoded.drawMilliseconds)
                        last = decoded
                    }
                    await context.emit(
                        Record(
                            image: image.image,
                            encoding: image.encoding.rawValue,
                            size: image.size.rawValue,
                            sourceWidth: image.width,
                            sourceHeight: image.height,
                            encodedBytes: image.byteCount,
                            strategy: strategy.name,
                            maxPixelSize: strategy.maxPixelSize,
                            subsampleFactor: strategy.subsampleFactor,
                            warmupRuns: 1,
                            runs: Self.runs,
                            totalMs: TimingSummary(total),
                            createMs: TimingSummary(create),
                            drawMs: TimingSummary(draw),
                            resultWidth: last?.width ?? 0,
                            resultHeight: last?.height ?? 0
                        )
                    )
                } catch {
                    await context.emitFailure(error, subject: subject(image, strategy: strategy.name))
                }
            }
        }
    }

    private func subject(_ image: EncodedImage, strategy: String?) -> [String: String] {
        var subject = ["image": image.image, "encoding": image.encoding.rawValue, "size": image.size.rawValue]
        subject["strategy"] = strategy
        return subject
    }

    /// Decodes `data` once with a new image source.
    ///
    /// The source is created inside the timed region because it caches what it has decoded.
    private static func decode(_ data: Data, strategy: Strategy) throws -> Decoded {
        let start = Timing.clock.now
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw BenchError("CGImageSource could not read the data.")
        }
        var options: [CFString: Any] = [:]
        if let factor = strategy.subsampleFactor {
            options[kCGImageSourceSubsampleFactor] = factor
        }
        let image: CGImage?
        if let maxPixelSize = strategy.maxPixelSize {
            // The remaining options match the thumbnail request of PaletteKit.
            options[kCGImageSourceCreateThumbnailFromImageAlways] = true
            options[kCGImageSourceThumbnailMaxPixelSize] = maxPixelSize
            options[kCGImageSourceCreateThumbnailWithTransform] = true
            options[kCGImageSourceShouldCacheImmediately] = true
            image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        } else {
            image = CGImageSourceCreateImageAtIndex(source, 0, options.isEmpty ? nil : options as CFDictionary)
        }
        guard let image else {
            throw BenchError("ImageIO returned no image.")
        }
        let created = Timing.clock.now

        guard
            let context = CGContext(
                data: nil,
                width: image.width,
                height: image.height,
                bitsPerComponent: 8,
                bytesPerRow: image.width * 4,
                space: ImageSupport.bitmapColorSpace(for: image),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else {
            throw BenchError("Could not create a \(image.width)x\(image.height) bitmap context.")
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let drawn = Timing.clock.now

        return Decoded(
            createMilliseconds: Timing.milliseconds(created - start),
            drawMilliseconds: Timing.milliseconds(drawn - created),
            width: image.width,
            height: image.height
        )
    }
}
