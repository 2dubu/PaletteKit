import Foundation
import PaletteKit

/// Measures how long `PaletteExtractor` takes, and how much memory it needs, for each encoded
/// test image at several downsampling limits.
struct ExtractionExperiment: Experiment {
    let name = "extraction"
    let summary = "PaletteExtractor time and memory footprint by downsampling limit"

    /// The full-resolution pass runs only up to this pixel count: above it, the decoded image
    /// risks the memory limit of the app.
    static let fullResolutionLimit = 12_000_000

    private struct Configuration: Sendable {
        let name: String
        /// The longest edge the image is reduced to, or `nil` for full resolution.
        let maximumPixelSize: Int?

        var configuration: PaletteExtractor.Configuration {
            PaletteExtractor.Configuration(maximumPixelSize: maximumPixelSize)
        }
    }

    /// Every pixel of the image at its full size: the palette the other configurations are compared with.
    private static let reference = Configuration(name: "full", maximumPixelSize: nil)

    private static let configurations: [Configuration] = [
        Configuration(name: "default", maximumPixelSize: PaletteExtractor.Configuration().maximumPixelSize),
        Configuration(name: "edge128", maximumPixelSize: 128),
        Configuration(name: "edge512", maximumPixelSize: 512),
        Configuration(name: "edge1000", maximumPixelSize: 1000),
    ]

    private struct MemoryRecord: Encodable, Sendable {
        /// `task_vm_info.phys_footprint` before the warm-up run.
        let footprintBeforeBytes: UInt64?
        /// `task_vm_info.phys_footprint` after the last timed run.
        let footprintAfterBytes: UInt64?
        /// The highest footprint polled during one additional run that is not timed.
        let peakDuringBytes: UInt64?
    }

    private struct PaletteEntry: Encodable, Sendable {
        let hex: String
        let proportion: Double
    }

    private struct ReferenceDistance: Encodable, Sendable {
        /// The proportion-weighted nearest-color distance in OKLab, averaged over both directions.
        let palette: Double
        /// The OKLab distance between the two dominant colors.
        let dominant: Double
    }

    private struct Record: Encodable, Sendable {
        let image: String
        let encoding: String
        let size: String
        let width: Int
        let height: Int
        let encodedBytes: Int
        let config: String
        /// The longest edge in pixels, or `nil` for full resolution.
        let maximumPixelSize: Int?
        let warmupRuns: Int
        let runs: Int
        /// The duration measured around `PaletteExtractor.palette(from:configuration:)`.
        let wallMs: TimingSummary
        let memory: MemoryRecord
        let palette: [PaletteEntry]
        /// Present when the reference configuration ran for the same image.
        let referenceDistance: ReferenceDistance?
    }

    private struct SkippedRecord: Encodable, Sendable {
        let image: String
        let encoding: String
        let size: String
        let config: String
        let skipped: String
    }

    func run(_ context: BenchContext) async throws {
        let images = await context.images.encodedImages(reportingTo: context)
        guard !images.isEmpty else {
            throw BenchError("No test image could be generated.")
        }
        let extractor = PaletteExtractor()

        for (index, image) in images.enumerated() {
            context.progress("\(index + 1)/\(images.count) \(image.label)")
            let data: Data
            do {
                data = try image.load()
            } catch {
                await context.emitFailure(error, subject: subject(image, config: nil))
                continue
            }

            // The reference runs first so that every later record can carry its distance to it.
            var referencePalette: Palette?
            if image.pixelCount > Self.fullResolutionLimit {
                await context.emit(
                    SkippedRecord(
                        image: image.image,
                        encoding: image.encoding.rawValue,
                        size: image.size.rawValue,
                        config: Self.reference.name,
                        skipped: "\(image.pixelCount) pixels exceed the \(Self.fullResolutionLimit) pixel limit"
                    )
                )
            } else {
                referencePalette = await measureAndEmit(
                    Self.reference,
                    image: image,
                    data: data,
                    extractor: extractor,
                    referencePalette: nil,
                    context: context
                )
            }

            for configuration in Self.configurations {
                await measureAndEmit(
                    configuration,
                    image: image,
                    data: data,
                    extractor: extractor,
                    referencePalette: referencePalette,
                    context: context
                )
            }
        }
    }

    @discardableResult
    private func measureAndEmit(
        _ configuration: Configuration,
        image: EncodedImage,
        data: Data,
        extractor: PaletteExtractor,
        referencePalette: Palette?,
        context: BenchContext
    ) async -> Palette? {
        // Full-resolution passes over a large image repeat less often.
        let runs = configuration.maximumPixelSize == nil && image.pixelCount > 4_000_000 ? 3 : 7
        do {
            let extraction = configuration.configuration
            let source = ImageSource.data(data)
            let footprintBefore = MemoryProbe.footprint()

            // The warm-up run absorbs first-use costs such as ImageIO plug-in loading.
            var palette = try await extractor.palette(from: source, configuration: extraction)
            var samples: [Double] = []
            for _ in 0..<runs {
                let start = Timing.clock.now
                palette = try await extractor.palette(from: source, configuration: extraction)
                samples.append(Timing.milliseconds(Timing.clock.now - start))
            }
            let footprintAfter = MemoryProbe.footprint()

            // The buffers of an extraction are released before it returns, so the footprint
            // before and after says little about its cost. One more run, which is not timed,
            // is polled for its peak.
            let sampler = PeakFootprintSampler()
            _ = try? await extractor.palette(from: source, configuration: extraction)
            let peak = sampler.stop()

            await context.emit(
                Record(
                    image: image.image,
                    encoding: image.encoding.rawValue,
                    size: image.size.rawValue,
                    width: image.width,
                    height: image.height,
                    encodedBytes: image.byteCount,
                    config: configuration.name,
                    maximumPixelSize: configuration.maximumPixelSize,
                    warmupRuns: 1,
                    runs: runs,
                    wallMs: TimingSummary(samples),
                    memory: MemoryRecord(
                        footprintBeforeBytes: footprintBefore,
                        footprintAfterBytes: footprintAfter,
                        peakDuringBytes: peak
                    ),
                    palette: palette.colors.map {
                        PaletteEntry(hex: $0.hex, proportion: ($0.proportion * 100_000).rounded() / 100_000)
                    },
                    referenceDistance: referencePalette.flatMap { Self.distance(from: $0, to: palette) }
                )
            )
            return palette
        } catch {
            await context.emitFailure(error, subject: subject(image, config: configuration.name))
            return nil
        }
    }

    private func subject(_ image: EncodedImage, config: String?) -> [String: String] {
        var subject = ["image": image.image, "encoding": image.encoding.rawValue, "size": image.size.rawValue]
        subject["config"] = config
        return subject
    }

    private static func oklab(_ color: PaletteColor) -> SIMD3<Double> {
        let oklch = color.oklch
        let hue = oklch.hue * .pi / 180
        return SIMD3(oklch.lightness, oklch.chroma * cos(hue), oklch.chroma * sin(hue))
    }

    private static func length(_ vector: SIMD3<Double>) -> Double {
        (vector * vector).sum().squareRoot()
    }

    /// Compares two palettes by where their colors are, not by their order.
    private static func distance(from reference: Palette, to candidate: Palette) -> ReferenceDistance? {
        let referenceColors = reference.colors.map { (color: oklab($0), share: $0.proportion) }
        let candidateColors = candidate.colors.map { (color: oklab($0), share: $0.proportion) }
        guard !referenceColors.isEmpty, !candidateColors.isEmpty else { return nil }

        func oneWay(
            _ from: [(color: SIMD3<Double>, share: Double)],
            _ to: [(color: SIMD3<Double>, share: Double)]
        ) -> Double {
            from.reduce(0) { sum, entry in
                sum + entry.share * (to.map { length(entry.color - $0.color) }.min() ?? 0)
            }
        }

        let palette = (oneWay(referenceColors, candidateColors) + oneWay(candidateColors, referenceColors)) / 2
        let dominant = length(referenceColors[0].color - candidateColors[0].color)
        return ReferenceDistance(
            palette: (palette * 100_000).rounded() / 100_000,
            dominant: (dominant * 100_000).rounded() / 100_000
        )
    }
}
