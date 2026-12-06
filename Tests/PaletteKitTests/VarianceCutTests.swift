import Foundation
import Testing
import simd
@testable import PaletteKit

@Suite("Variance-cut clustering")
struct VarianceCutTests {
    private func color(_ rgb: RGB, weight: Double) -> WeightedColor {
        let histogram = ColorHistogram(
            image: RasterImage(pixels: [rgb.red, rgb.green, rgb.blue, 255], width: 1, height: 1, gamut: .sRGB),
            filters: .none
        )
        var color = histogram.weightedColors()[0]
        color.weight = weight
        return color
    }

    @Test("two separated groups become two clusters at their means")
    func separatesGroups() {
        let reds = [color(RGB(red: 200, green: 30, blue: 30), weight: 60), color(RGB(red: 210, green: 40, blue: 40), weight: 60)]
        let blues = [color(RGB(red: 30, green: 30, blue: 200), weight: 40), color(RGB(red: 40, green: 40, blue: 210), weight: 40)]

        let clusters = VarianceCut.clusters(of: reds + blues, maxCount: 2).sorted { $0.population > $1.population }

        #expect(clusters.map(\.population) == [120, 80])
        #expect(simd_distance(clusters[0].lab, (reds[0].lab + reds[1].lab) / 2) < 1e-9)
        #expect(simd_distance(clusters[1].lab, (blues[0].lab + blues[1].lab) / 2) < 1e-9)
    }

    @Test("one cluster is the weighted mean of every color")
    func singleCluster() {
        let colors = [color(RGB(red: 200, green: 30, blue: 30), weight: 30), color(RGB(red: 30, green: 30, blue: 200), weight: 10)]

        let clusters = VarianceCut.clusters(of: colors, maxCount: 1)

        #expect(clusters.count == 1)
        #expect(clusters[0].population == 40)
        #expect(simd_distance(clusters[0].lab, (colors[0].lab * 30 + colors[1].lab * 10) / 40) < 1e-9)
    }

    @Test("a small distant color is separated before two large similar ones")
    func prefersLargestErrorReduction() {
        let dark = color(RGB(red: 40, green: 40, blue: 40), weight: 100)
        let slightlyLighter = color(RGB(red: 60, green: 60, blue: 60), weight: 100)
        let accent = color(RGB(red: 255, green: 220, blue: 0), weight: 10)

        let clusters = VarianceCut.clusters(of: [dark, slightlyLighter, accent], maxCount: 2)

        #expect(clusters.contains { $0.population == 10 && simd_distance($0.lab, accent.lab) < 1e-9 })
        #expect(clusters.contains { $0.population == 200 })
    }

    @Test("colors in one grid cell cannot be divided")
    func stopsAtGridResolution() {
        let colors = [color(RGB(red: 100, green: 100, blue: 100), weight: 5), color(RGB(red: 101, green: 100, blue: 100), weight: 5)]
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
                    colors.append(color(RGB(red: UInt8(red), green: UInt8(green), blue: UInt8(blue)), weight: Double(red + 1)))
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
