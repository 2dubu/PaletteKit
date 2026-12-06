#if canImport(SwiftUI) && canImport(UIKit)
import Testing
@testable import PaletteKit

@Suite("SwatchMap.color/textColor (for:fallback:)")
struct SwatchMapLookupTests {
    private static func makeSwatch(role: SwatchRole,
                                   red: UInt8, green: UInt8, blue: UInt8) -> Swatch {
        Swatch(color: PaletteColor(red: red, green: green, blue: blue), role: role)
    }

    private static func fullMap() -> SwatchMap {
        SwatchMap(
            vibrant:      makeSwatch(role: .vibrant,      red: 200, green: 80, blue: 40),
            muted:        makeSwatch(role: .muted,        red: 150, green: 110, blue: 90),
            darkVibrant:  makeSwatch(role: .darkVibrant,  red: 70, green: 50, blue: 35),
            darkMuted:    makeSwatch(role: .darkMuted,    red: 30, green: 20, blue: 10),
            lightVibrant: makeSwatch(role: .lightVibrant, red: 240, green: 200, blue: 180),
            lightMuted:   makeSwatch(role: .lightMuted,   red: 220, green: 210, blue: 200)
        )
    }

    @Test("color(for:fallback:) returns the role's swatch color when present")
    func colorPresent() {
        let map = Self.fullMap()
        let result = map.color(for: .vibrant, fallback: .black)
        #expect(result.rgb == RGB(red: 200, green: 80, blue: 40))
    }

    @Test("color(for:fallback:) returns fallback when role is absent")
    func colorAbsent() {
        let map = SwatchMap()
        let result = map.color(for: .vibrant, fallback: .white)
        #expect(result.rgb == RGB(red: 255, green: 255, blue: 255))
    }

    @Test("color(for:fallback:) handles each of the six roles independently")
    func colorEachRole() {
        let map = Self.fullMap()
        let expected: [(SwatchRole, RGB)] = [
            (.vibrant,      RGB(red: 200, green: 80, blue: 40)),
            (.muted,        RGB(red: 150, green: 110, blue: 90)),
            (.darkVibrant,  RGB(red: 70, green: 50, blue: 35)),
            (.darkMuted,    RGB(red: 30, green: 20, blue: 10)),
            (.lightVibrant, RGB(red: 240, green: 200, blue: 180)),
            (.lightMuted,   RGB(red: 220, green: 210, blue: 200))
        ]
        for (role, rgb) in expected {
            #expect(map.color(for: role, fallback: .black).rgb == rgb)
        }
    }

    @Test("textColor(for:fallback:) returns the text color of the role's swatch")
    func textColorPresent() {
        let map = Self.fullMap()
        // White on the dark swatch and black on the light one.
        #expect(map.textColor(for: .darkMuted, fallback: .black).rgb == RGB(red: 255, green: 255, blue: 255))
        #expect(map.textColor(for: .lightMuted, fallback: .white).rgb == RGB(red: 0, green: 0, blue: 0))
    }

    @Test("textColor(for:fallback:) returns fallback when role is absent")
    func textColorAbsent() {
        let map = SwatchMap()
        #expect(map.textColor(for: .darkMuted, fallback: .black).rgb == RGB(red: 0, green: 0, blue: 0))
        #expect(map.textColor(for: .lightMuted, fallback: .white).rgb == RGB(red: 255, green: 255, blue: 255))
    }
}

@Suite("Optional<SwatchMap> convenience overloads")
struct OptionalSwatchMapLookupTests {
    private static func makeSwatch(role: SwatchRole,
                                   red: UInt8, green: UInt8, blue: UInt8) -> Swatch {
        Swatch(color: PaletteColor(red: red, green: green, blue: blue), role: role)
    }

    private static func mapWithVibrantOnly() -> SwatchMap {
        SwatchMap(vibrant: makeSwatch(role: .vibrant, red: 160, green: 30, blue: 30))
    }

    @Test("nil SwatchMap returns fallback for every property")
    func nilMap() {
        let map: SwatchMap? = nil
        #expect(map.color(for: .vibrant, fallback: .black).rgb == RGB(red: 0, green: 0, blue: 0))
        #expect(map.textColor(for: .vibrant, fallback: .black).rgb == RGB(red: 0, green: 0, blue: 0))
    }

    @Test("non-nil SwatchMap with absent role returns fallback")
    func absentRole() {
        let map: SwatchMap? = Self.mapWithVibrantOnly()
        #expect(map.color(for: .muted, fallback: .black).rgb == RGB(red: 0, green: 0, blue: 0))
        #expect(map.textColor(for: .darkMuted, fallback: .black).rgb == RGB(red: 0, green: 0, blue: 0))
    }

    @Test("non-nil SwatchMap with present role returns swatch property")
    func presentRole() {
        let map: SwatchMap? = Self.mapWithVibrantOnly()
        #expect(map.color(for: .vibrant, fallback: .black).rgb == RGB(red: 160, green: 30, blue: 30))
        // The swatch is dark, so its text color is white, not the fallback.
        #expect(map.textColor(for: .vibrant, fallback: .black).rgb == RGB(red: 255, green: 255, blue: 255))
    }
}
#endif
