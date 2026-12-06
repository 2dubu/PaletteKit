#if canImport(UIKit)
import Foundation
import CoreGraphics

/// In-memory cache for palettes and semantic swatches.
///
/// Async graphic views use ``shared`` by default. Supply a separate instance
/// to keep their cached results independent.
///
/// Thread-safe through `NSCache`, with automatic eviction under memory pressure.
public final class PaletteCache: @unchecked Sendable {
    /// The default cache used by async graphic views.
    public static let shared = PaletteCache(countLimit: 100)

    /// Advisory entry-count limit for NSCache; not a strict maximum.
    public let countLimit: Int

    private final class Entry {
        let palette: Palette
        let swatches: SwatchMap
        weak var sourceImage: CGImage?
        init(palette: Palette, swatches: SwatchMap, sourceImage: CGImage?) {
            self.palette = palette
            self.swatches = swatches
            self.sourceImage = sourceImage
        }
    }

    private final class KeyBox: NSObject {
        let value: ResolutionContext.StorageKey
        init(_ value: ResolutionContext.StorageKey) { self.value = value }
        override var hash: Int { value.hashValue }
        override func isEqual(_ object: Any?) -> Bool {
            guard let other = object as? KeyBox else { return false }
            return value == other.value
        }
    }

    private let store: NSCache<KeyBox, Entry>

    /// Creates a cache.
    ///
    /// - Parameter countLimit: About how many results to keep. The system
    ///   may evict entries before the limit is reached, or keep a few more.
    public init(countLimit: Int = 100) {
        self.countLimit = countLimit
        let store = NSCache<KeyBox, Entry>()
        store.countLimit = countLimit
        self.store = store
    }

    func entry(forKey key: ResolutionContext.StorageKey) -> (palette: Palette, swatches: SwatchMap)? {
        guard let entry = store.object(forKey: KeyBox(key)) else { return nil }
        if case .cgImage(let identity) = key.source {
            guard let requested = identity.image, entry.sourceImage === requested else { return nil }
        }
        return (entry.palette, entry.swatches)
    }

    func set(palette: Palette, swatches: SwatchMap, forKey key: ResolutionContext.StorageKey) {
        let sourceImage: CGImage?
        if case .cgImage(let identity) = key.source {
            sourceImage = identity.image
        } else {
            sourceImage = nil
        }
        store.setObject(Entry(palette: palette, swatches: swatches, sourceImage: sourceImage),
                        forKey: KeyBox(key))
    }

    /// Removes every cached entry, for example on sign-out or a theme reset.
    public func removeAll() {
        store.removeAllObjects()
    }
}
#endif
