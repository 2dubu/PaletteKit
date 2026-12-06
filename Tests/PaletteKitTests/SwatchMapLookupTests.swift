#if canImport(SwiftUI) && canImport(UIKit)
import Testing
@testable import PaletteKit

@Suite("SwatchMap.color/titleTextColor/bodyTextColor (for:fallback:)")
struct SwatchMapLookupTests {
    private static func makeSwatch(role: SwatchRole,
                                   red: UInt8, green: UInt8, blue: UInt8) -> Swatch {
        let color = PaletteColor(red: red, green: green, blue: blue)
        return Swatch(
            color: color,
            role: role,
            titleTextColor: .white,
            bodyTextColor: .black
        )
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

    @Test("titleTextColor(for:fallback:) returns the swatch's title color when present")
    func titleColorPresent() {
        let map = Self.fullMap()
        let result = map.titleTextColor(for: .vibrant, fallback: .black)
        #expect(result.rgb == RGB(red: 255, green: 255, blue: 255))
    }

    @Test("titleTextColor(for:fallback:) returns fallback when role is absent")
    func titleColorAbsent() {
        let map = SwatchMap()
        let result = map.titleTextColor(for: .darkMuted, fallback: .black)
        #expect(result.rgb == RGB(red: 0, green: 0, blue: 0))
    }

    @Test("bodyTextColor(for:fallback:) returns the swatch's body color when present")
    func bodyColorPresent() {
        let map = Self.fullMap()
        let result = map.bodyTextColor(for: .vibrant, fallback: .white)
        #expect(result.rgb == RGB(red: 0, green: 0, blue: 0))
    }

    @Test("bodyTextColor(for:fallback:) returns fallback when role is absent")
    func bodyColorAbsent() {
        let map = SwatchMap()
        let result = map.bodyTextColor(for: .lightMuted, fallback: .white)
        #expect(result.rgb == RGB(red: 255, green: 255, blue: 255))
    }
}

@Suite("Optional<SwatchMap> convenience overloads")
struct OptionalSwatchMapLookupTests {
    private static func makeSwatch(role: SwatchRole,
                                   red: UInt8, green: UInt8, blue: UInt8) -> Swatch {
        let color = PaletteColor(red: red, green: green, blue: blue)
        return Swatch(
            color: color,
            role: role,
            titleTextColor: .white,
            bodyTextColor: .black
        )
    }

    private static func mapWithVibrantOnly() -> SwatchMap {
        SwatchMap(vibrant: makeSwatch(role: .vibrant, red: 200, green: 80, blue: 40))
    }

    @Test("nil SwatchMap returns fallback for every property")
    func nilMap() {
        let map: SwatchMap? = nil
        #expect(map.color(for: .vibrant, fallback: .black).rgb == RGB(red: 0, green: 0, blue: 0))
        #expect(map.titleTextColor(for: .vibrant, fallback: .black).rgb == RGB(red: 0, green: 0, blue: 0))
        #expect(map.bodyTextColor(for: .vibrant, fallback: .white).rgb == RGB(red: 255, green: 255, blue: 255))
    }

    @Test("non-nil SwatchMap with absent role returns fallback")
    func absentRole() {
        let map: SwatchMap? = Self.mapWithVibrantOnly()
        #expect(map.color(for: .muted, fallback: .black).rgb == RGB(red: 0, green: 0, blue: 0))
        #expect(map.titleTextColor(for: .darkMuted, fallback: .black).rgb == RGB(red: 0, green: 0, blue: 0))
        #expect(map.bodyTextColor(for: .lightVibrant, fallback: .white).rgb == RGB(red: 255, green: 255, blue: 255))
    }

    @Test("non-nil SwatchMap with present role returns swatch property")
    func presentRole() {
        let map: SwatchMap? = Self.mapWithVibrantOnly()
        #expect(map.color(for: .vibrant, fallback: .black).rgb == RGB(red: 200, green: 80, blue: 40))
        #expect(map.titleTextColor(for: .vibrant, fallback: .black).rgb == RGB(red: 255, green: 255, blue: 255))
        #expect(map.bodyTextColor(for: .vibrant, fallback: .white).rgb == RGB(red: 0, green: 0, blue: 0))
    }
}
#endif
