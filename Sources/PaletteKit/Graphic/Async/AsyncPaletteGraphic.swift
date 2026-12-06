#if canImport(UIKit) && canImport(SwiftUI)
import SwiftUI

/// SwiftUI palette-driven graphic that loads its source asynchronously.
///
/// `AsyncPaletteGraphic` is the async-loading sibling of
/// ``PaletteGraphic``: pass an ``ImageSource`` (URL, raw data, CGImage)
/// and the view extracts the palette internally before rendering.
///
/// Two init styles:
///
/// **Simple** — auto-renders ``PaletteGraphic`` on success, shows a
/// placeholder during loading and on failure:
///
/// ```swift
/// AsyncPaletteGraphic(image: .url(url)) {
///     Color.gray.opacity(0.1)  // placeholder
/// }
/// ```
///
/// **Phase-based** (mirrors `AsyncImage`) — caller renders every
/// resolution phase, enabling telemetry, secondary UI composition,
/// custom error rendering, etc:
///
/// ```swift
/// AsyncPaletteGraphic(image: .url(url)) { phase in
///     switch phase {
///     case .empty, .loading: ProgressView()
///     case .success(let palette, let swatches, _):
///         HStack {
///             PaletteGraphic(palette: palette, swatches: swatches, configuration: .init())
///             swatchChipBar(palette)
///         }
///     case .failure(let error):
///         Text(error.localizedDescription)
///     }
/// }
/// ```
///
/// For a UIKit equivalent see ``AsyncPaletteGraphicView``.
@MainActor
public struct AsyncPaletteGraphic<Content: View>: View {
    private let image: ImageSource
    private let extractionConfiguration: PaletteExtractor.Configuration
    private let cache: PaletteCache?
    private let cacheKey: AnyHashable?
    private let onFailure: ((any Error) -> Void)?
    private let content: (AsyncPaletteGraphicPhase) -> Content

    @StateObject private var loader = AsyncPaletteGraphicLoader()
    @Environment(\.asyncPaletteGraphicTransition) private var transition

    /// Internal designated init — both public inits delegate here.
    init(
        image: ImageSource,
        extractionConfiguration: PaletteExtractor.Configuration,
        cache: PaletteCache?,
        cacheKey: AnyHashable?,
        onFailure: ((any Error) -> Void)?,
        @ViewBuilder content: @escaping (AsyncPaletteGraphicPhase) -> Content
    ) {
        self.image = image
        self.extractionConfiguration = extractionConfiguration
        self.cache = cache
        self.cacheKey = cacheKey
        self.onFailure = onFailure
        self.content = content
    }

    /// Phase-based init. Caller renders every resolution phase. Mirrors
    /// `AsyncImage(url:scale:transaction:content:)`'s phase overload —
    /// no callback parameters (observe via the phase itself).
    public init(
        image: ImageSource,
        extractionConfiguration: PaletteExtractor.Configuration = .init(),
        cache: PaletteCache? = .shared,
        cacheKey: AnyHashable? = nil,
        @ViewBuilder content: @escaping (AsyncPaletteGraphicPhase) -> Content
    ) {
        self.init(
            image: image,
            extractionConfiguration: extractionConfiguration,
            cache: cache,
            cacheKey: cacheKey,
            onFailure: nil,
            content: content
        )
    }

    public var body: some View {
        let context = ResolutionContext(
            image: image, configuration: extractionConfiguration, cacheKey: cacheKey
        )
        let phase = loader.phase(for: context, cache: cache)
        ZStack {
            content(phase)
        }
        // Animating the phase change itself lets the outgoing placeholder
        // fade out while the graphic fades in. A transition on the content
        // alone only faded the graphic in over an empty background.
        .animation(Self.animates(phase) ? transition?.animation : nil, value: phase.kind)
        .task(id: context) {
            loader.onFailure = onFailure
            loader.load(context: context, cache: cache)
        }
    }

    /// A newly extracted result animates; one served from the cache appears at once.
    private static func animates(_ phase: AsyncPaletteGraphicPhase) -> Bool {
        if case .success(_, _, let fromCache) = phase {
            return !fromCache
        }
        return false
    }
}

// MARK: - Convenience init (auto-render PaletteGraphic + placeholder)

extension AsyncPaletteGraphic where Content == AnyView {
    /// Convenience init that auto-renders ``PaletteGraphic`` on success
    /// and shows `placeholder` during loading and on failure. Use the
    /// phase-based init when you need to observe phases or compose
    /// secondary UI alongside the resolved graphic.
    ///
    /// `swatchStrategy` is no longer a top-level parameter; set it via
    /// `configuration.swatchStrategy` on the supplied `Configuration`.
    public init<Placeholder: View>(
        image: ImageSource,
        extractionConfiguration: PaletteExtractor.Configuration = .init(),
        configuration: PaletteGraphic.Configuration = .init(),
        cache: PaletteCache? = .shared,
        cacheKey: AnyHashable? = nil,
        onFailure: ((any Error) -> Void)? = nil,
        @ViewBuilder placeholder: @escaping () -> Placeholder
    ) {
        self.init(
            image: image,
            extractionConfiguration: extractionConfiguration,
            cache: cache,
            cacheKey: cacheKey,
            onFailure: onFailure
        ) { phase in
            AnyView(
                Group {
                    switch phase {
                    case .success(let palette, let swatches, _):
                        PaletteGraphic(
                            palette: palette,
                            swatches: swatches,
                            configuration: configuration
                        )
                    case .empty, .loading, .failure:
                        placeholder()
                    }
                }
            )
        }
    }

    /// Convenience init with default placeholder (`Color.clear`).
    public init(
        image: ImageSource,
        extractionConfiguration: PaletteExtractor.Configuration = .init(),
        configuration: PaletteGraphic.Configuration = .init(),
        cache: PaletteCache? = .shared,
        cacheKey: AnyHashable? = nil,
        onFailure: ((any Error) -> Void)? = nil
    ) {
        self.init(
            image: image,
            extractionConfiguration: extractionConfiguration,
            configuration: configuration,
            cache: cache,
            cacheKey: cacheKey,
            onFailure: onFailure,
            placeholder: { Color.clear }
        )
    }
}
#endif
