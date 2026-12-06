#if canImport(UIKit) && canImport(SwiftUI)
import SwiftUI

/// A view that extracts a palette from an image and then draws a
/// ``PaletteGraphic``.
///
/// Pass an ``ImageSource`` and the view extracts the palette off the main
/// thread, caches it, and draws the graphic. There are two ways to create
/// one.
///
/// The simple form draws a ``PaletteGraphic`` on success and a placeholder
/// while loading and on failure:
///
/// ```swift
/// AsyncPaletteGraphic(image: .url(url)) {
///     Color.gray.opacity(0.1)  // placeholder
/// }
/// ```
///
/// The phase form, like `AsyncImage`, hands you each phase so you can draw
/// your own loading and error states or add views beside the graphic:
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
/// In UIKit, use ``AsyncPaletteGraphicView``.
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

    /// Creates a view that draws whatever you return for each phase.
    ///
    /// - Parameters:
    ///   - image: The image to extract the palette from.
    ///   - extractionConfiguration: The settings for the extraction.
    ///   - cache: The cache for results, or `nil` to extract every time.
    ///   - cacheKey: A stable key that lets `.data` and `.cgImage` sources be
    ///     cached. URLs are cached without one.
    ///   - content: A closure that returns the view for a phase.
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
    /// Creates a view that draws a ``PaletteGraphic`` on success and your
    /// placeholder while loading and on failure.
    ///
    /// - Parameters:
    ///   - image: The image to extract the palette from.
    ///   - extractionConfiguration: The settings for the extraction.
    ///   - configuration: The style of the graphic.
    ///   - cache: The cache for results, or `nil` to extract every time.
    ///   - cacheKey: A stable key that lets `.data` and `.cgImage` sources be
    ///     cached. URLs are cached without one.
    ///   - onFailure: A closure called on the main actor when extraction
    ///     fails. It is not called on cancellation.
    ///   - placeholder: A closure that returns the placeholder.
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

    /// Creates a view that draws a ``PaletteGraphic`` on success and is
    /// clear while loading and on failure.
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
