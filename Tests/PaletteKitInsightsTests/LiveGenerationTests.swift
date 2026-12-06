import Foundation
import Testing
@testable import PaletteKit
@testable import PaletteKitInsights

@Suite("PaletteKitInsights live")
struct LiveGenerationTests {
    /// Only runs where Apple Intelligence is available; skipped otherwise so CI stays green.
    @Test(.enabled(if: {
        guard #available(iOS 26, macOS 26, visionOS 26, *) else { return false }
        return PaletteInsightsGenerator().isAvailable
    }()))
    @available(iOS 26, macOS 26, visionOS 26, *)
    func generatesNameAndSummary() async throws {
        let generator = PaletteInsightsGenerator()
        let palette = Palette(
            colors: [
                PaletteColor(red: 200, green: 90, blue: 40, population: 60, proportion: 0.6),
                PaletteColor(red: 240, green: 200, blue: 70, population: 40, proportion: 0.4),
            ]
        )
        let insights = try await generator.insights(for: palette, locale: Locale(identifier: "en_US"))

        #expect(!insights.name.isEmpty)
        #expect(!insights.summary.isEmpty)
        #expect(!insights.summary.contains("#"))
        #expect(insights.summary.rangeOfCharacter(from: .decimalDigits) == nil)
    }
}
