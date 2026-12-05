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
/// See ``ExtractionOptions`` for tunable parameters and
/// <doc:GettingStarted> for a runnable example.
public struct PaletteExtractor: Sendable {
    private let loader: PixelLoader
    private let sampler: PixelSampler
    private let builder: PaletteBuilder

    // Paired CPU extractions differ only in colorCount.
    private struct PreparedExtraction {
        let buffer: PixelBuffer
        let sampled: SampledPixels
        var convertedPixels: [PixelTriplet]?
    }

    /// Create a new extractor. Extractors are cheap: construct as needed.
    public init() {
        self.loader = PixelLoader()
        self.sampler = PixelSampler()
        self.builder = PaletteBuilder()
    }

    /// Extract a palette of representative colors.
    ///
    /// Runs the full pipeline: decode → downsample → filter → (optional OKLCH
    /// conversion) → quantize → assemble. Returns a ``Palette`` sorted by
    /// population.
    ///
    /// - Parameters:
    ///   - source: Where to read pixels from. See ``ImageSource``.
    ///   - options: Quality, filters, quantizer selection, etc. See
    ///     ``ExtractionOptions``.
    /// - Throws: ``PaletteError`` for decoding failures, empty input, or
    ///   filter-empty input when `fallbackStrategy == .fail`. `CancellationError`
    ///   when the calling task is cancelled.
    public func palette(
        from source: ImageSource,
        options: ExtractionOptions = .init()
    ) async throws -> Palette {
        var prepared: PreparedExtraction?
        return try await palette(from: source, options: options, prepared: &prepared)
    }

    func paletteAndSwatches(
        from source: ImageSource,
        options: ExtractionOptions
    ) async throws -> (palette: Palette, swatches: SwatchMap?) {
        switch options.quantizer {
        case .custom, .metal:
            let palette = try await palette(from: source, options: options)
            let swatches = try? await swatches(from: source, options: options)
            return (palette, swatches)
        case .auto, .cpu:
            var prepared: PreparedExtraction?
            let palette = try await palette(from: source, options: options, prepared: &prepared)
            var swatchOptions = options
            if swatchOptions.colorCount < 16 { swatchOptions.colorCount = 16 }
            let swatchPalette = try? await self.palette(
                from: source,
                options: swatchOptions,
                prepared: &prepared
            )
            return (palette, swatchPalette.map { SwatchClassifier().classify(palette: $0) })
        }
    }

    private func palette(
        from source: ImageSource,
        options: ExtractionOptions,
        prepared: inout PreparedExtraction?
    ) async throws -> Palette {
        try validate(options: options)
        try Task.checkCancellation()

        let signposter = PaletteKitLog.signposter
        let signpostID = signposter.makeSignpostID()
        let signpostState = signposter.beginInterval("extract", id: signpostID)
        defer { signposter.endInterval("extract", signpostState) }

        var timingsBuilder = ExtractionTimingsBuilder()
        let collectTimings = options.collectTimings
        let clock = ContinuousClock()
        let totalStart = clock.now

        let buffer: PixelBuffer
        let sampled: SampledPixels
        if let prepared {
            buffer = prepared.buffer
            sampled = prepared.sampled
        } else {
            let (loaded, decodeDuration) = try measure {
                try loader.load(source: source, options: options)
            }
            buffer = loaded
            if collectTimings { timingsBuilder.set(decode: decodeDuration) }
            try Task.checkCancellation()

            let (filtered, sampleDuration) = try measure {
                try sampler.sample(buffer: buffer, options: options)
            }
            sampled = filtered
            if collectTimings { timingsBuilder.set(sample: sampleDuration) }
            try Task.checkCancellation()
            prepared = PreparedExtraction(buffer: buffer, sampled: sampled)
        }

        let outputColorSpace: ColorSpace = {
            switch options.colorSpace {
            case .oklch: return buffer.colorSpace
            case .sRGB: return .sRGB
            case .displayP3: return .displayP3
            }
        }()

        if sampled.triplets.isEmpty {
            switch options.fallbackStrategy {
            case .fail:
                throw PaletteError.allPixelsFiltered
            case .averageOnly, .relax:
                let timings = collectTimings ? buildTimings(&timingsBuilder, clock: clock, totalStart: totalStart) : nil
                let fallback = builder.averageFallback(
                    buffer: buffer,
                    quality: options.quality.strideValue,
                    colorSpaceUsed: outputColorSpace,
                    timings: timings
                )
                // OKLCH extraction returns sRGB colors, so the raw average of a
                // Display P3 source needs the same conversion as quantized ones.
                guard options.colorSpace == .oklch, buffer.colorSpace == .displayP3 else { return fallback }
                return Palette(
                    colors: fallback.colors.map { color in
                        PaletteColor(
                            rgb: OKLCHConversion.displayP3ToSRGB(color.rgb),
                            population: color.population,
                            proportion: color.proportion
                        )
                    },
                    colorSpaceUsed: fallback.colorSpaceUsed,
                    timings: fallback.timings
                )
            }
        }

        let quantizer = resolveQuantizer(options: options, pixelCount: sampled.triplets.count)
        try await quantizer.prepare()

        // An image with few distinct colors needs no quantization. Returning
        // its colors here keeps them exact; the OKLCH path would round each
        // one through 8-bit lightness, chroma, and hue first. A custom
        // quantizer still receives every extraction.
        if options.colorSpace == .oklch, !options.quantizer.isCustom {
            let (exact, exactDuration) = try measure {
                try MmcqEngine.shortCircuitUniqueColors(
                    pixels: sampled.triplets,
                    maxColors: options.colorCount
                )
            }
            if let exact {
                if collectTimings {
                    timingsBuilder.set(quantize: exactDuration)
                    timingsBuilder.set(quantizerUsed: quantizer.name)
                }
                let timings = collectTimings ? buildTimings(&timingsBuilder, clock: clock, totalStart: totalStart) : nil
                return builder.build(
                    quantized: buffer.colorSpace == .displayP3 ? exact.map(Self.convertingDisplayP3ToSRGB) : exact,
                    colorSpaceUsed: outputColorSpace,
                    timings: timings
                )
            }
        }

        let pixelsForQuantization: [PixelTriplet]
        if options.colorSpace == .oklch {
            if let converted = prepared?.convertedPixels {
                pixelsForQuantization = converted
            } else {
                pixelsForQuantization = BatchConversion.pixelsToOKLCHScaled(
                    sampled.triplets,
                    sourceSpace: buffer.colorSpace
                )
                prepared?.convertedPixels = pixelsForQuantization
            }
        } else {
            pixelsForQuantization = sampled.triplets
        }

        let (quantized, quantizeDuration) = try await measure {
            try await quantizer.quantize(
                pixels: pixelsForQuantization,
                maxColors: options.colorCount
            )
        }
        if collectTimings {
            timingsBuilder.set(quantize: quantizeDuration)
            timingsBuilder.set(quantizerUsed: quantizer.name)
        }
        try Task.checkCancellation()

        let finalQuantized: [QuantizedColor]
        if options.colorSpace == .oklch {
            finalQuantized = BatchConversion.scaledOKLCHToRGB(quantized)
        } else {
            finalQuantized = quantized
        }

        let timings = collectTimings ? buildTimings(&timingsBuilder, clock: clock, totalStart: totalStart) : nil

        return builder.build(
            quantized: finalQuantized,
            colorSpaceUsed: outputColorSpace,
            timings: timings
        )
    }

    /// Convenience: returns the single most representative color.
    ///
    /// Runs palette extraction with the supplied options and returns the color
    /// with the highest population. A `colorCount` below the valid palette
    /// range is normalized to 5 for this convenience method. Use
    /// ``palette(from:options:)`` when you need the full result.
    public func dominantColor(
        from source: ImageSource,
        options: ExtractionOptions = .init()
    ) async throws -> PaletteColor? {
        var opts = options
        if opts.colorCount < 2 { opts.colorCount = 5 }
        let palette = try await palette(from: source, options: opts)
        return palette.dominant
    }

    /// Extract semantic swatches classified into six OKLCH-based roles.
    ///
    /// Runs a richer (16-color) extraction internally so the classifier has
    /// enough candidates for every role. Roles that don't clear their
    /// lightness / chroma bands are returned as `nil`.
    public func swatches(
        from source: ImageSource,
        options: ExtractionOptions = .init()
    ) async throws -> SwatchMap {
        var opts = options
        if opts.colorCount < 16 { opts.colorCount = 16 }
        let palette = try await palette(from: source, options: opts)
        return SwatchClassifier().classify(palette: palette)
    }

    private static func convertingDisplayP3ToSRGB(_ entry: QuantizedColor) -> QuantizedColor {
        let rgb = OKLCHConversion.displayP3ToSRGB(RGB(r: entry.color.r, g: entry.color.g, b: entry.color.b))
        return QuantizedColor(color: PixelTriplet(r: rgb.r, g: rgb.g, b: rgb.b), population: entry.population)
    }

    private func resolveQuantizer(options: ExtractionOptions, pixelCount: Int) -> any Quantizer {
        switch options.quantizer {
        case .auto:
            return MmcqQuantizer()
        case .cpu:
            return MmcqQuantizer()
        case .metal:
            return metalOrCPUFallback(pixelCount: pixelCount)
        case .custom(let quantizer):
            return quantizer
        }
    }

    private func metalOrCPUFallback(pixelCount: Int) -> any Quantizer {
        #if canImport(Metal)
        #if DEBUG
        if pixelCount < 1_000_000 {
            PaletteKitLog.extraction.notice(
                """
                [PaletteKit] quantizer: .metal selected with sampled pixel count = \(pixelCount). \
                Metal yields a 5-10% quantize speedup only above ~1M sampled pixels. \
                If you want maximum color accuracy on large inputs, also set Downsample.disabled. \
                Otherwise .auto (CPU) is the right default.
                """
            )
        }
        #endif
        return MetalMmcqQuantizer()
        #else
        PaletteKitLog.extraction.notice("Metal requested but unavailable on this platform — using CPU.")
        return MmcqQuantizer()
        #endif
    }

    private func validate(options: ExtractionOptions) throws {
        guard options.colorCount >= 2, options.colorCount <= 256 else {
            throw PaletteError.decodingFailed(reason: "colorCount must be between 2 and 256; got \(options.colorCount).")
        }
    }

    private func buildTimings(
        _ builder: inout ExtractionTimingsBuilder,
        clock: ContinuousClock,
        totalStart: ContinuousClock.Instant
    ) -> ExtractionTimings {
        builder.set(total: totalStart.duration(to: clock.now))
        return builder.build()
    }
}

private extension QuantizerSelection {
    var isCustom: Bool {
        if case .custom = self { return true }
        return false
    }
}
