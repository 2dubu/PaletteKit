import Foundation
import Testing
@testable import PaletteKit
@testable import PaletteKitInsights

@Suite("InsightsPrompt")
struct InsightsPromptTests {
    private func palette(_ colors: [PaletteColor]) -> Palette {
        Palette(colors: colors)
    }

    @Test("serializes hex + rounded percentage")
    @available(iOS 26, macOS 26, visionOS 26, *)
    func serializes() {
        let p = palette([
            PaletteColor(red: 18, green: 58, blue: 143, population: 50, proportion: 0.5),
            PaletteColor(red: 242, green: 194, blue: 0, population: 50, proportion: 0.5),
        ])
        let text = InsightsPrompt.prompt(for: p, guidance: nil)
        #expect(text.contains("#123a8f (50%)"))
        #expect(text.contains("#f2c200 (50%)"))
    }

    @Test("caps at six colors")
    @available(iOS 26, macOS 26, visionOS 26, *)
    func caps() {
        let many = (0..<10).map { i in
            PaletteColor(red: UInt8(i), green: 0, blue: 0, population: 1, proportion: 0.1)
        }
        let text = InsightsPrompt.prompt(for: palette(many), guidance: nil)
        let count = text.components(separatedBy: "#").count - 1
        #expect(count == 6)
    }

    @Test("appends guidance when present, omits when nil or blank")
    @available(iOS 26, macOS 26, visionOS 26, *)
    func guidance() {
        let p = palette([PaletteColor(red: 10, green: 20, blue: 30, population: 1, proportion: 1)])
        #expect(InsightsPrompt.prompt(for: p, guidance: "playful tone").contains("Additional guidance: playful tone"))
        #expect(!InsightsPrompt.prompt(for: p, guidance: nil).contains("Additional guidance"))
        #expect(!InsightsPrompt.prompt(for: p, guidance: "   ").contains("Additional guidance"))
    }

    @Test("language display name resolves from locale")
    @available(iOS 26, macOS 26, visionOS 26, *)
    func language() {
        #expect(InsightsPrompt.languageDisplayName(for: Locale(identifier: "ko_KR")) == "Korean")
        #expect(InsightsPrompt.languageDisplayName(for: Locale(identifier: "ja_JP")) == "Japanese")
    }

    @Test("instructions carry role, hard rules, few-shot, and language directive")
    @available(iOS 26, macOS 26, visionOS 26, *)
    func instructions() {
        let text = InsightsPrompt.instructionsText(for: Locale(identifier: "ko_KR"))
        #expect(text.contains("You are a curator"))
        #expect(text.contains("MUST be 2 to 3 words"))
        #expect(text.contains("single sentence"))
        #expect(text.contains("Ember Harvest"))            // few-shot example present
        #expect(text.contains("You MUST respond in Korean"))
    }
}
