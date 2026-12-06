import Foundation
import Testing
import simd
@testable import PaletteKit

@Suite("Variance-cut clustering")
struct VarianceCutTests {
    private func color(_ rgb: RGB, weight: Double) -> WeightedColor {
        let histogram = ColorHistogram(
            image: RasterImage(pixels: [rgb.r, rgb.g, rgb.b, 255], width: 1, height: 1, gamut: .sRGB),
            filters: .none
        )
        var color = histogram.weightedColors()[0]
        color.weight = weight
        return color
    }

    @Test("two separated groups become two clusters at their means")
    func separatesGroups() {
        let reds = [color(RGB(r: 200, g: 30, b: 30), weight: 60), color(RGB(r: 210, g: 40, b: 40), weight: 60)]
        let blues = [color(RGB(r: 30, g: 30, b: 200), weight: 40), color(RGB(r: 40, g: 40, b: 210), weight: 40)]

        let clusters = VarianceCut.clusters(of: reds + blues, maxCount: 2).sorted { $0.population > $1.population }

        #expect(clusters.map(\.population) == [120, 80])
        #expect(simd_distance(clusters[0].lab, (reds[0].lab + reds[1].lab) / 2) < 1e-9)
        #expect(simd_distance(clusters[1].lab, (blues[0].lab + blues[1].lab) / 2) < 1e-9)
    }

    @Test("one cluster is the weighted mean of every color")
    func singleCluster() {
        let colors = [color(RGB(r: 200, g: 30, b: 30), weight: 30), color(RGB(r: 30, g: 30, b: 200), weight: 10)]

        let clusters = VarianceCut.clusters(of: colors, maxCount: 1)

        #expect(clusters.count == 1)
        #expect(clusters[0].population == 40)
        #expect(simd_distance(clusters[0].lab, (colors[0].lab * 30 + colors[1].lab * 10) / 40) < 1e-9)
    }

    @Test("a small distant color is separated before two large similar ones")
    func prefersLargestErrorReduction() {
        let dark = color(RGB(r: 40, g: 40, b: 40), weight: 100)
        let slightlyLighter = color(RGB(r: 60, g: 60, b: 60), weight: 100)
        let accent = color(RGB(r: 255, g: 220, b: 0), weight: 10)

        let clusters = VarianceCut.clusters(of: [dark, slightlyLighter, accent], maxCount: 2)

        #expect(clusters.contains { $0.population == 10 && simd_distance($0.lab, accent.lab) < 1e-9 })
        #expect(clusters.contains { $0.population == 200 })
    }

    @Test("colors in one grid cell cannot be divided")
    func stopsAtGridResolution() {
        let colors = [color(RGB(r: 100, g: 100, b: 100), weight: 5), color(RGB(r: 101, g: 100, b: 100), weight: 5)]
        #expect(colors[0].cell == colors[1].cell)

        let clusters = VarianceCut.clusters(of: colors, maxCount: 8)

        #expect(clusters.count == 1)
        #expect(clusters[0].population == 10)
    }

    @Test("population is preserved and the result is repeatable")
    func preservesPopulation() {
        var colors: [WeightedColor] = []
        for red in stride(from: 0, through: 255, by: 51) {
            for green in stride(from: 0, through: 255, by: 51) {
                for blue in stride(from: 0, through: 255, by: 51) {
                    colors.append(color(RGB(r: UInt8(red), g: UInt8(green), b: UInt8(blue)), weight: Double(red + 1)))
                }
            }
        }

        let first = VarianceCut.clusters(of: colors, maxCount: 16)
        let second = VarianceCut.clusters(of: colors, maxCount: 16)

        let clusteredPopulation: Double = first.reduce(0) { $0 + $1.population }
        let totalWeight: Double = colors.reduce(0) { $0 + $1.weight }
        #expect(first.count == 16)
        #expect(clusteredPopulation == totalWeight)
        #expect(first.map(\.lab) == second.map(\.lab))
        #expect(VarianceCut.clusters(of: [], maxCount: 4).isEmpty)
    }
}
