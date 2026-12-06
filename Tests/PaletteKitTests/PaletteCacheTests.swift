#if canImport(UIKit)
import Foundation
import Testing
@testable import PaletteKit

@Suite("PaletteCache")
struct PaletteCacheTests {
    private static func key(_ name: String) -> ResolutionContext.StorageKey {
        ResolutionContext(
            image: .url(URL(fileURLWithPath: "/unused.png")),
            configuration: .init(),
            cacheKey: AnyHashable(name)
        ).storageKey
    }

    @Test("set then get returns the stored entry")
    func setThenGet() {
        let cache = PaletteCache(countLimit: 4)
        let palette = AsyncTestSupport.makePalette()
        let swatches = SwatchMap(vibrant: Swatch(color: palette.colors[0], role: .vibrant))
        cache.set(palette: palette, swatches: swatches, forKey: Self.key("test-key"))
        let entry = cache.entry(forKey: Self.key("test-key"))
        #expect(entry?.palette == palette)
        #expect(entry?.swatches == swatches)
    }

    @Test("get on empty cache returns nil")
    func getMiss() {
        let cache = PaletteCache(countLimit: 4)
        #expect(cache.entry(forKey: Self.key("missing-key")) == nil)
    }

    @Test("removeAll removes all entries")
    func removeAll() {
        let cache = PaletteCache(countLimit: 4)
        cache.set(palette: AsyncTestSupport.makePalette(), swatches: SwatchMap(), forKey: Self.key("key-a"))
        cache.set(palette: AsyncTestSupport.makePalette(), swatches: SwatchMap(), forKey: Self.key("key-b"))
        cache.removeAll()
        #expect(cache.entry(forKey: Self.key("key-a")) == nil)
        #expect(cache.entry(forKey: Self.key("key-b")) == nil)
    }

    @Test("shared singleton is the same instance across calls")
    func sharedSingleton() {
        #expect(PaletteCache.shared === PaletteCache.shared)
    }

    @Test("default countLimit is 100")
    func defaultLimit() {
        let cache = PaletteCache()
        #expect(cache.countLimit == 100)
    }
}
#endif
