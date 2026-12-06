#if canImport(UIKit)
import Foundation
import CryptoKit
import SwiftUI

/// Identifies a resolution attempt by image source + extraction configuration +
/// optional caller-supplied cache key. Hashable for `.task(id:)` and for
/// `PaletteCache` lookups.
struct ResolutionContext: Hashable {
    let image: ImageSource
    let configuration: PaletteExtractor.Configuration
    let cacheKey: AnyHashable?

    init(image: ImageSource, configuration: PaletteExtractor.Configuration, cacheKey: AnyHashable?) {
        self.image = image
        self.configuration = configuration
        self.cacheKey = cacheKey
    }

    /// A caller key supplements the source and extraction configuration.
    /// Digests and weak references avoid retaining source images in the cache.
    struct StorageKey: Hashable {
        let source: SourceIdentity
        let configuration: PaletteExtractor.Configuration
        let caller: AnyHashable?
    }

    enum SourceIdentity: Hashable {
        case url(String)
        case data(SHA256.Digest)
        case cgImage(ImageIdentity)
    }

    /// Hash/equality remain fixed even after the source is released. Cache
    /// lookups separately validate the weak image to reject reused addresses.
    final class ImageIdentity: Hashable {
        let id: ObjectIdentifier
        private(set) weak var image: CGImage?

        init(_ image: CGImage) {
            self.id = ObjectIdentifier(image)
            self.image = image
        }

        static func == (lhs: ImageIdentity, rhs: ImageIdentity) -> Bool { lhs.id == rhs.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    /// Builds the cache identity. Encoded data is hashed here rather than in
    /// `init`, because views create and compare contexts on the main thread
    /// far more often than they reach the cache.
    var storageKey: StorageKey {
        let source: SourceIdentity
        switch image {
        case .url(let url): source = .url(url.absoluteString)
        case .data(let data): source = .data(SHA256.hash(data: data))
        case .cgImage(let image): source = .cgImage(ImageIdentity(image))
        }
        return StorageKey(source: source, configuration: configuration, caller: cacheKey)
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(configuration)
        hasher.combine(cacheKey)
        switch image {
        case .url(let url): hasher.combine(url.absoluteString)
        case .data(let data): hasher.combine(data)
        case .cgImage(let image): hasher.combine(ObjectIdentifier(image))
        }
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        guard lhs.configuration == rhs.configuration, lhs.cacheKey == rhs.cacheKey else {
            return false
        }
        switch (lhs.image, rhs.image) {
        case (.url(let lhs), .url(let rhs)):
            return lhs.absoluteString == rhs.absoluteString
        case (.data(let lhs), .data(let rhs)):
            // Copies of one `Data` share storage, which settles the common
            // case without comparing every byte.
            return sharesStorage(lhs, rhs) || lhs == rhs
        case (.cgImage(let lhs), .cgImage(let rhs)):
            return lhs === rhs
        default:
            return false
        }
    }

    private static func sharesStorage(_ lhs: Data, _ rhs: Data) -> Bool {
        guard lhs.count == rhs.count else { return false }
        return lhs.withUnsafeBytes { lhsBytes in
            rhs.withUnsafeBytes { rhsBytes in lhsBytes.baseAddress == rhsBytes.baseAddress }
        }
    }

    var isCacheable: Bool {
        if cacheKey != nil { return true }
        if case .url = image { return true }
        return false
    }
}

/// Shared loader used by both ``AsyncPaletteGraphic`` (SwiftUI) and
/// ``AsyncPaletteGraphicView`` (UIKit). Owns the in-flight `Task`,
/// integrates with ``PaletteCache``, and publishes a 4-state machine.
@MainActor
final class AsyncPaletteGraphicLoader: ObservableObject {
    @Published private(set) var phase: AsyncPaletteGraphicPhase = .empty

    /// Telemetry callback fired on extraction failure (not on cancellation).
    var onFailure: ((any Error) -> Void)?
    /// Telemetry callback fired on successful resolution. The third
    /// parameter is `true` when the result came from ``PaletteCache``
    /// (synchronous resolution, no transition); `false` when newly
    /// extracted.
    var onSuccess: ((Palette, SwatchMap?, _ fromCache: Bool) -> Void)?

    /// Produces the palette and swatches for a load. Tests replace it to
    /// control when and how an extraction finishes.
    var extract: @Sendable (ImageSource, PaletteExtractor.Configuration) async throws -> (palette: Palette, swatches: SwatchMap) = {
        try await PaletteExtractor().paletteAndSwatches(from: $0, configuration: $1)
    }

    private var task: Task<Void, Never>?
    private var lastContext: ResolutionContext?

    /// The phase to show for `context` before ``load(context:cache:)`` has
    /// run for it.
    ///
    /// A view calls `load` from a task, one frame after it first appears.
    /// Reporting a cached result here lets that first frame show the graphic
    /// instead of the placeholder.
    func phase(for context: ResolutionContext, cache: PaletteCache?) -> AsyncPaletteGraphicPhase {
        // Only a loader that has not started anything looks ahead, so the
        // cache key, which hashes `Data` sources, is computed at most once.
        guard case .empty = phase, lastContext == nil,
              let cache, context.isCacheable,
              let entry = cache.entry(forKey: context.storageKey)
        else { return phase }
        return .success(palette: entry.palette, swatches: entry.swatches, fromCache: true)
    }

    /// Trigger a load. Cache hit lands in `.success` synchronously; miss
    /// transitions to `.loading` and kicks off an extraction `Task`.
    /// Cancels any in-flight `Task` for a previous context.
    func load(context: ResolutionContext, cache: PaletteCache?) {
        load(context: context, cache: cache, bypassCache: false)
    }

    private func load(context: ResolutionContext, cache: PaletteCache?, bypassCache: Bool) {
        // Same context as last call — short-circuit unless we're in a
        // restartable phase (caller can retry .failure or .empty by
        // re-invoking load).
        if !bypassCache, context == lastContext {
            switch phase {
            case .success, .loading:
                return
            case .empty, .failure:
                break
            }
        }

        task?.cancel()
        lastContext = context

        let storageKey = cache != nil && context.isCacheable ? context.storageKey : nil

        // Cache hit path — synchronous resolution.
        if !bypassCache, let cache, let storageKey, let entry = cache.entry(forKey: storageKey) {
            phase = .success(palette: entry.palette, swatches: entry.swatches, fromCache: true)
            onSuccess?(entry.palette, entry.swatches, true)
            return
        }

        // Cache miss path — go async.
        phase = .loading
        let extract = self.extract
        let onSuccessCallback = onSuccess
        let onFailureCallback = onFailure
        task = Task { [weak self] in
            do {
                let (palette, swatches) = try await extract(context.image, context.configuration)
                try Task.checkCancellation()
                guard let self else { return }
                if let cache, let storageKey {
                    cache.set(palette: palette, swatches: swatches, forKey: storageKey)
                }
                self.phase = .success(palette: palette, swatches: swatches, fromCache: false)
                onSuccessCallback?(palette, swatches, false)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.phase = .failure(error)
                onFailureCallback?(error)
            }
        }
    }

    /// Like ``load(context:cache:)`` but bypasses the same-context
    /// short-circuit and cache lookup. A fresh result replaces the cache entry.
    /// Use when the underlying source has changed in a
    /// way the context can't see (e.g., on-disk file rewrite for a URL
    /// that hashes the same).
    func forceLoad(context: ResolutionContext, cache: PaletteCache?) {
        load(context: context, cache: cache, bypassCache: true)
    }

    /// Cancel any in-flight resolution. Safe to call repeatedly.
    @discardableResult
    func cancel() -> Task<Void, Never>? {
        let cancelled = task
        cancelled?.cancel()
        task = nil
        // Forget only an interrupted load so it can restart. A completed
        // result stays current, so loading its context again is still a no-op.
        if case .loading = phase { lastContext = nil }
        return cancelled
    }

    /// Cancel any in-flight resolution and forget the current result, so
    /// the next load starts over even for the same context.
    func reset() {
        cancel()
        lastContext = nil
        phase = .empty
    }

    deinit {
        task?.cancel()
    }
}
#endif
