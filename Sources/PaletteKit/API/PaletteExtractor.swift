import CoreGraphics
import Foundation

/// Entry point for extracting palettes, dominant colors, and semantic swatches from an image.
///
/// `PaletteExtractor` is a `Sendable` value type with no mutable state: create one per
/// call site, share one across actors, or cache a single static instance — all behave the
/// same. All public methods are `async throws` and honour cooperative cancellation via
/// `Task.cancel()`.
///
/// ```swift
/// let extractor = PaletteExtractor()
/// let palette = try await extractor.palette(from: .url(imageURL))
/// ```
///
/// See ``Configuration`` for tunable parameters and
/// <doc:GettingStarted> for a runnable example.
public struct PaletteExtractor: Sendable {
    /// Create a new extractor. Extractors are cheap: construct as needed.
    public init() {}

    /// Extract a palette of representative colors.
    ///
    /// Decodes the image at a reduced size, groups its pixels into clusters of
    /// similar color in OKLab, and returns each cluster's mean color as sRGB,
    /// sorted by population.
    ///
    /// - Parameters:
    ///   - source: Where to read pixels from. See ``ImageSource``.
    ///   - configuration: Color count, filters, and downsampling. See
    ///     ``Configuration``.
    /// - Throws: ``PaletteError`` for decoding failures, empty input, an
    ///   invalid configuration, or an image whose pixels are all filtered out.
    ///   `CancellationError` when the calling task is cancelled.
    public func palette(
        from source: ImageSource,
        configuration: Configuration = .init()
    ) async throws -> Palette {
        try analyze(source, configuration: configuration).palette(colorCount: configuration.maximumColorCount)
    }

    /// Returns the single most representative color.
    ///
    /// This is the first color of ``palette(from:configuration:)`` for the
    /// same configuration, so it depends on `maximumColorCount`: a larger
    /// count divides broad regions into more clusters before the largest one
    /// is chosen.
    public func dominantColor(
        from source: ImageSource,
        configuration: Configuration = .init()
    ) async throws -> PaletteColor {
        let palette = try await palette(from: source, configuration: configuration)
        guard let dominant = palette.dominant else { throw PaletteError.allPixelsFiltered }
        return dominant
    }

    /// Extract semantic swatches classified into six OKLCH-based roles.
    ///
    /// Roles are chosen from a fixed number of clusters, so the result does not
    /// depend on `maximumColorCount`. Roles that don't clear their lightness
    /// and chroma bands are `nil`.
    public func swatches(
        from source: ImageSource,
        configuration: Configuration = .init()
    ) async throws -> SwatchMap {
        try analyze(source, configuration: configuration).swatches()
    }

    /// Extract a palette and semantic swatches from one decode of the image.
    ///
    /// The results equal those of ``palette(from:configuration:)`` and
    /// ``swatches(from:configuration:)``, without reading the image twice.
    public func paletteAndSwatches(
        from source: ImageSource,
        configuration: Configuration = .init()
    ) async throws -> (palette: Palette, swatches: SwatchMap) {
        let analysis = try analyze(source, configuration: configuration)
        return (analysis.palette(colorCount: configuration.maximumColorCount), analysis.swatches())
    }

    private func analyze(_ source: ImageSource, configuration: Configuration) throws -> ColorAnalysis {
        let edgeLimit = try Self.validatedEdgeLimit(for: configuration)
        try Task.checkCancellation()

        let signposter = PaletteKitLog.signposter
        let state = signposter.beginInterval("extract")
        defer { signposter.endInterval("extract", state) }

        let image = try signposter.withIntervalSignpost("decode") {
            try ImageRasterizer().rasterize(source, maxEdge: edgeLimit)
        }
        try Task.checkCancellation()

        let histogram = try signposter.withIntervalSignpost("scan") {
            try Self.histogram(of: image, configuration: configuration)
        }
        try Task.checkCancellation()

        return ColorAnalysis(histogram: histogram, gamut: image.gamut)
    }

    private static func validatedEdgeLimit(for configuration: Configuration) throws -> Int? {
        guard (1...256).contains(configuration.maximumColorCount) else {
            throw PaletteError.invalidConfiguration(
                reason: "maximumColorCount must be between 1 and 256; got \(configuration.maximumColorCount)."
            )
        }
        if let size = configuration.maximumPixelSize, size <= 0 {
            throw PaletteError.invalidConfiguration(reason: "maximumPixelSize must be positive; got \(size).")
        }
        return configuration.maximumPixelSize
    }

    /// Reads the image with the requested filters, loosening them step by
    /// step when they reject every pixel and the configuration allows it.
    private static func histogram(of image: RasterImage, configuration: Configuration) throws -> ColorHistogram {
        var filters = PixelFilters(
            ignoresWhite: configuration.ignoresWhite,
            whiteThreshold: configuration.whiteThreshold,
            alphaThreshold: configuration.alphaThreshold,
            minimumSaturation: configuration.minimumSaturation
        )
        var histogram = ColorHistogram(image: image, filters: filters)
        guard histogram.pixelCount == 0 else { return histogram }
        guard configuration.fallbackStrategy == .relax else { throw PaletteError.allPixelsFiltered }

        if filters.ignoresWhite {
            filters.ignoresWhite = false
            histogram = ColorHistogram(image: image, filters: filters)
        }
        if histogram.pixelCount == 0 {
            histogram = ColorHistogram(image: image, filters: .none)
        }
        // Only an image with no visible pixel at all gets this far.
        guard histogram.pixelCount > 0 else { throw PaletteError.allPixelsFiltered }
        return histogram
    }
}

/// The colors of one image, reduced far enough that a palette of any size and
/// the swatch candidates come from it without reading the image again.
struct ColorAnalysis: Sendable {
    /// The number of clusters swatch roles are chosen from, whatever palette
    /// size the caller asked for.
    static let swatchCandidateCount = 32

    private let colors: [WeightedColor]
    private let exactColors: [RGB: Int]?
    private let gamut: RasterGamut

    init(histogram: ColorHistogram, gamut: RasterGamut) {
        self.colors = histogram.weightedColors()
        self.exactColors = histogram.exactColors
        self.gamut = gamut
    }

    func palette(colorCount: Int) -> Palette {
        var populations: [RGB: Int] = [:]
        if let exactColors, exactColors.count <= colorCount {
            // The image holds no more colors than requested, so each one is
            // returned as it is instead of as a cluster mean.
            for (color, population) in exactColors {
                let rgb = gamut == .sRGB ? color : OKLab.srgb(from: OKLab.lab(from: color, gamut: gamut))
                populations[rgb, default: 0] += population
            }
        } else {
            for cluster in VarianceCut.clusters(of: colors, maxCount: colorCount) {
                populations[OKLab.srgb(from: cluster.lab), default: 0] += Int(cluster.population.rounded())
            }
        }

        let total = populations.values.reduce(0, +)
        let sorted = populations.sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            // Equal populations fall back to the channel values, so the order
            // never depends on dictionary iteration.
            return (lhs.key.red, lhs.key.green, lhs.key.blue) < (rhs.key.red, rhs.key.green, rhs.key.blue)
        }
        return Palette(colors: sorted.map { rgb, population in
            PaletteColor(
                rgb: rgb,
                population: population,
                proportion: total > 0 ? Double(population) / Double(total) : 0
            )
        })
    }

    func swatches() -> SwatchMap {
        SwatchClassifier().classify(palette: palette(colorCount: Self.swatchCandidateCount))
    }
}
