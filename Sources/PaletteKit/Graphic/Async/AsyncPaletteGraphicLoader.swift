#if canImport(UIKit)
import Foundation
import CryptoKit
import SwiftUI

/// Identifies a resolution attempt by image source + extraction options +
/// optional caller-supplied cache key. Hashable for `.task(id:)` and for
/// `PaletteCache` lookups.
struct ResolutionContext: Hashable {
    let image: ImageSource
    let options: ExtractionOptions
    let cacheKey: AnyHashable?

    init(image: ImageSource, options: ExtractionOptions, cacheKey: AnyHashable?) {
        self.image = image
        self.options = options
        self.cacheKey = cacheKey
        self.optionsFingerprint = Self.optionsFingerprint(options)
    }

    /// A caller key supplements the source and extraction options.
    /// Digests and weak references avoid retaining source images in the cache.
    struct StorageKey: Hashable {
        let source: SourceIdentity
        let options: String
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

    private let optionsFingerprint: String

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
        return StorageKey(source: source, options: optionsFingerprint, caller: cacheKey)
    }

    private static func optionsFingerprint(_ options: ExtractionOptions) -> String {
        // Timing collection does not invalidate a cached palette.
        "c\(options.colorCount)" +
        "-q\(options.quality.strideValue)" +
        "-cs\(options.colorSpace.hashKey)" +
        "-iw\(options.ignoreWhite ? "T" : "F")" +
        "-wt\(options.whiteThreshold)" +
        "-at\(options.alphaThreshold)" +
        "-ms\(options.minSaturation)" +
        "-fs\(options.fallbackStrategy.hashKey)" +
        "-ao\(options.autoOrient ? "T" : "F")" +
        "-ds\(downsampleFingerprint(options.downsample))" +
        "-qz\(options.quantizer.hashKey)"
    }

    private static func downsampleFingerprint(_ downsample: Downsample) -> String {
        switch downsample {
        case .disabled: return "d"
        case .automatic(let maxPixels): return "a\(maxPixels)"
        case .maxEdge(let edge): return "e\(edge)"
        }
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(optionsFingerprint)
        hasher.combine(cacheKey)
        switch image {
        case .url(let url): hasher.combine(url.absoluteString)
        case .data(let data): hasher.combine(data)
        case .cgImage(let image): hasher.combine(ObjectIdentifier(image))
        }
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        guard lhs.optionsFingerprint == rhs.optionsFingerprint, lhs.cacheKey == rhs.cacheKey else {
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

    private var task: Task<Void, Never>?
    private var lastContext: ResolutionContext?
    private let extractor = PaletteExtractor()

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
        let extractor = self.extractor
        let onSuccessCallback = onSuccess
        let onFailureCallback = onFailure
        task = Task { [weak self] in
            do {
                let (palette, swatches) = try await extractor.paletteAndSwatches(
                    from: context.image,
                    options: context.options
                )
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

// MARK: - ColorSpace hashing helper

private extension ColorSpace {
    var hashKey: Int {
        switch self {
        case .sRGB: return 0
        case .displayP3: return 1
        case .oklch: return 2
        }
    }
}

private extension Quality {
    var hashKey: Int { strideValue }
}

private extension FallbackStrategy {
    var hashKey: Int {
        switch self {
        case .relax: return 0
        case .fail: return 1
        case .averageOnly: return 2
        }
    }
}

private extension QuantizerSelection {
    /// `.custom` only contributes its case discriminant — the underlying
    /// `any Quantizer` is opaque. Callers using `.custom` should pass an
    /// explicit `cacheKey` if they need cache differentiation.
    var hashKey: Int {
        switch self {
        case .auto: return 0
        case .cpu: return 1
        case .metal: return 2
        case .custom: return 3
        }
    }
}
#endif
