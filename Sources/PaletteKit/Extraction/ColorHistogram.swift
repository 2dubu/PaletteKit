import Foundation
import simd

/// The rules that decide which pixels take part in an extraction.
struct PixelFilters: Sendable, Equatable {
    var ignoresWhite: Bool
    var whiteThreshold: UInt8
    var alphaThreshold: UInt8
    var minimumSaturation: Double

    /// Filters that accept every pixel with any opacity.
    static let none = PixelFilters(ignoresWhite: false, whiteThreshold: 255, alphaThreshold: 1, minimumSaturation: 0)
}

/// One occupied histogram bin, reduced to the mean color of its pixels.
struct WeightedColor: Sendable {
    /// The mean color in OKLab.
    var lab: SIMD3<Double>
    /// The number of pixels the bin holds.
    var weight: Double
    /// The position on the coarse OKLab grid that clustering cuts along.
    var cell: SIMD3<UInt8>
}

/// A single pass over an image that keeps what clustering needs: how many
/// pixels fall in each 5-bit RGB bin and the sum of their channels.
///
/// Sums rather than bin centers are kept so a cluster's color is the true mean
/// of its pixels, and so an image of a few flat colors yields those colors.
struct ColorHistogram: Sendable {
    /// The most distinct colors tracked exactly; matches the largest palette.
    static let exactColorLimit = 256

    private static let binCount = 1 << 15
    private static let fieldsPerBin = 4

    /// For each bin: pixel count, then the red, green, and blue sums.
    private var bins: [UInt64]
    private let gamut: RasterGamut

    /// The number of pixels that passed the filters.
    private(set) var pixelCount = 0

    /// Every distinct color with its pixel count, or `nil` once the image
    /// showed more than ``exactColorLimit`` colors.
    private(set) var exactColors: [RGB: Int]? = [:]

    init(image: RasterImage, filters: PixelFilters) {
        bins = [UInt64](repeating: 0, count: Self.binCount * Self.fieldsPerBin)
        gamut = image.gamut
        scan(image, filters: filters)
    }

    private mutating func scan(_ image: RasterImage, filters: PixelFilters) {
        // A fully transparent pixel has no color to recover, so it never counts.
        let minimumAlpha = max(filters.alphaThreshold, 1)
        let whiteThreshold = UInt32(filters.whiteThreshold)
        var accepted = 0
        var distinct: [RGB: Int]? = [:]

        image.pixels.withUnsafeBufferPointer { pixels in
            bins.withUnsafeMutableBufferPointer { bins in
                var offset = 0
                let end = image.width * image.height * 4
                while offset < end {
                    defer { offset += 4 }
                    let alpha = pixels[offset + 3]
                    if alpha < minimumAlpha { continue }

                    var red = UInt32(pixels[offset])
                    var green = UInt32(pixels[offset + 1])
                    var blue = UInt32(pixels[offset + 2])
                    if alpha != 255 {
                        // The raster stores color multiplied by alpha; divide
                        // it back out so a translucent color is not darkened.
                        let divisor = UInt32(alpha)
                        red = min(255, (red * 255 + divisor / 2) / divisor)
                        green = min(255, (green * 255 + divisor / 2) / divisor)
                        blue = min(255, (blue * 255 + divisor / 2) / divisor)
                    }

                    if filters.ignoresWhite, red > whiteThreshold, green > whiteThreshold, blue > whiteThreshold {
                        continue
                    }
                    if filters.minimumSaturation > 0 {
                        let strongest = max(red, green, blue)
                        let weakest = min(red, green, blue)
                        if strongest == 0 || Double(strongest - weakest) < filters.minimumSaturation * Double(strongest) {
                            continue
                        }
                    }

                    let bin = Int((red >> 3) << 10 | (green >> 3) << 5 | (blue >> 3)) * Self.fieldsPerBin
                    bins[bin] += 1
                    bins[bin + 1] += UInt64(red)
                    bins[bin + 2] += UInt64(green)
                    bins[bin + 3] += UInt64(blue)
                    accepted += 1

                    if distinct != nil {
                        distinct![RGB(red: UInt8(red), green: UInt8(green), blue: UInt8(blue)), default: 0] += 1
                        if distinct!.count > Self.exactColorLimit { distinct = nil }
                    }
                }
            }
        }
        pixelCount = accepted
        exactColors = distinct
    }

    /// The occupied bins as weighted OKLab colors, in bin order.
    func weightedColors() -> [WeightedColor] {
        var colors: [WeightedColor] = []
        bins.withUnsafeBufferPointer { bins in
            for bin in 0..<Self.binCount {
                let base = bin * Self.fieldsPerBin
                let count = bins[base]
                guard count > 0 else { continue }
                let weight = Double(count)
                let mean = SIMD3(Double(bins[base + 1]), Double(bins[base + 2]), Double(bins[base + 3])) / weight
                let lab = OKLab.lab(fromChannels: mean, gamut: gamut)
                colors.append(WeightedColor(lab: lab, weight: weight, cell: Self.cell(for: lab)))
            }
        }
        return colors
    }

    /// Places a color on a grid of 32 steps per axis that spans every color a
    /// Display P3 image can hold.
    private static func cell(for lab: SIMD3<Double>) -> SIMD3<UInt8> {
        func step(_ value: Double, from lower: Double, to upper: Double) -> UInt8 {
            UInt8(min(max((value - lower) / (upper - lower) * 32, 0), 31))
        }
        return SIMD3(step(lab.x, from: 0, to: 1), step(lab.y, from: -0.4, to: 0.4), step(lab.z, from: -0.4, to: 0.4))
    }
}
