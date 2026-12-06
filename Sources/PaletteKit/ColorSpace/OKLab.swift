import Foundation
import simd

/// The RGB color space an image is rasterized into before its pixels are read.
enum RasterGamut: Sendable {
    case sRGB
    case displayP3
}

/// Conversions between 8-bit RGB and OKLab, the perceptual space PaletteKit
/// clusters in. Vectors hold lightness in `x`, the green–red axis in `y`, and
/// the blue–yellow axis in `z`.
enum OKLab {
    /// Linear-light values of the 256 channel levels. sRGB and Display P3
    /// share this transfer function.
    private static let linearLevels: [Double] = (0...255).map { level in
        let encoded = Double(level) / 255
        return encoded <= 0.04045 ? encoded / 12.92 : pow((encoded + 0.055) / 1.055, 2.4)
    }

    /// Converts channel values in `0...255` to OKLab. Fractional values, such
    /// as the mean of several pixels, are linearized by interpolating between
    /// the two nearest levels.
    static func lab(fromChannels channels: SIMD3<Double>, gamut: RasterGamut) -> SIMD3<Double> {
        var linear = SIMD3(linearize(channels.x), linearize(channels.y), linearize(channels.z))
        if gamut == .displayP3 {
            linear = linearSRGB(fromLinearDisplayP3: linear)
        }
        return lab(fromLinearSRGB: linear)
    }

    static func lab(from rgb: RGB, gamut: RasterGamut = .sRGB) -> SIMD3<Double> {
        lab(fromChannels: SIMD3(Double(rgb.red), Double(rgb.green), Double(rgb.blue)), gamut: gamut)
    }

    /// Converts OKLab to 8-bit sRGB. A color outside the sRGB gamut keeps its
    /// lightness and hue and loses only as much chroma as it takes to fit.
    static func srgb(from lab: SIMD3<Double>) -> RGB {
        let lightness = min(max(lab.x, 0), 1)
        var linear = linearSRGB(from: SIMD3(lightness, lab.y, lab.z))
        if !isInGamut(linear) {
            var inside = 0.0
            var outside = 1.0
            for _ in 0..<16 {
                let scale = (inside + outside) / 2
                if isInGamut(linearSRGB(from: SIMD3(lightness, lab.y * scale, lab.z * scale))) {
                    inside = scale
                } else {
                    outside = scale
                }
            }
            linear = linearSRGB(from: SIMD3(lightness, lab.y * inside, lab.z * inside))
        }
        return RGB(red: encode(linear.x), green: encode(linear.y), blue: encode(linear.z))
    }

    static func lch(from lab: SIMD3<Double>) -> OKLCH {
        var hue = atan2(lab.z, lab.y) * 180 / .pi
        if hue < 0 { hue += 360 }
        return OKLCH(lightness: lab.x, chroma: (lab.y * lab.y + lab.z * lab.z).squareRoot(), hue: hue)
    }

    // MARK: - Building blocks

    private static func linearize(_ channel: Double) -> Double {
        let clamped = min(max(channel, 0), 255)
        let lower = Int(clamped)
        guard lower < 255 else { return 1 }
        let fraction = clamped - Double(lower)
        return linearLevels[lower] + (linearLevels[lower + 1] - linearLevels[lower]) * fraction
    }

    private static func encode(_ linear: Double) -> UInt8 {
        let clamped = min(max(linear, 0), 1)
        let encoded = clamped <= 0.003_130_8
            ? 12.92 * clamped
            : 1.055 * pow(clamped, 1 / 2.4) - 0.055
        return UInt8(min(max((encoded * 255).rounded(), 0), 255))
    }

    /// Whether every channel is displayable. The tolerance of half an 8-bit
    /// step keeps rounding noise from triggering a chroma reduction.
    private static func isInGamut(_ linear: SIMD3<Double>) -> Bool {
        let tolerance = 0.000_15
        return linear.min() >= -tolerance && linear.max() <= 1 + tolerance
    }

    /// Linear Display P3 to linear sRGB through XYZ D65 (CSS Color 4).
    /// Channels stay signed and may exceed one: clipping here would discard
    /// the part of Display P3 outside the sRGB gamut.
    private static func linearSRGB(fromLinearDisplayP3 p3: SIMD3<Double>) -> SIMD3<Double> {
        SIMD3(
            1.224_940_176_3 * p3.x - 0.224_940_176_3 * p3.y,
            -0.042_056_954_7 * p3.x + 1.042_056_954_7 * p3.y,
            -0.019_637_554_6 * p3.x - 0.078_636_045_6 * p3.y + 1.098_273_600_1 * p3.z
        )
    }

    private static func lab(fromLinearSRGB linear: SIMD3<Double>) -> SIMD3<Double> {
        let l = cbrt(0.412_221_470_8 * linear.x + 0.536_332_536_3 * linear.y + 0.051_445_992_9 * linear.z)
        let m = cbrt(0.211_903_498_2 * linear.x + 0.680_699_545_1 * linear.y + 0.107_396_956_6 * linear.z)
        let s = cbrt(0.088_302_461_9 * linear.x + 0.281_718_837_6 * linear.y + 0.629_978_700_5 * linear.z)
        return SIMD3(
            0.210_454_255_3 * l + 0.793_617_785_0 * m - 0.004_072_046_8 * s,
            1.977_998_495_1 * l - 2.428_592_205_0 * m + 0.450_593_709_9 * s,
            0.025_904_037_1 * l + 0.782_771_766_2 * m - 0.808_675_766_0 * s
        )
    }

    private static func linearSRGB(from lab: SIMD3<Double>) -> SIMD3<Double> {
        let lRoot = lab.x + 0.396_337_777_4 * lab.y + 0.215_803_757_3 * lab.z
        let mRoot = lab.x - 0.105_561_345_8 * lab.y - 0.063_854_172_8 * lab.z
        let sRoot = lab.x - 0.089_484_177_5 * lab.y - 1.291_485_548_0 * lab.z
        let l = lRoot * lRoot * lRoot
        let m = mRoot * mRoot * mRoot
        let s = sRoot * sRoot * sRoot
        return SIMD3(
            4.076_741_662_1 * l - 3.307_711_591_3 * m + 0.230_969_929_2 * s,
            -1.268_438_004_6 * l + 2.609_757_401_1 * m - 0.341_319_396_5 * s,
            -0.004_196_086_3 * l - 0.703_418_614_7 * m + 1.707_614_701_0 * s
        )
    }
}
