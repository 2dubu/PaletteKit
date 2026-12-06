#if canImport(UIKit)
import UIKit

/// A UIKit view that extracts a palette from an image and then draws a
/// ``PaletteGraphicView``.
///
/// Assign an ``ImageSource`` to ``imageSource`` and the view extracts the
/// palette off the main thread, caches it, and draws the graphic. While the
/// extraction runs, and if it fails, the view shows ``placeholderView``. In
/// SwiftUI, use ``AsyncPaletteGraphic``.
///
/// ```swift
/// let view = AsyncPaletteGraphicView(frame: .zero)
/// view.placeholderView = UIView()  // your custom placeholder
/// view.onSuccess = { palette, swatches in /* analytics */ }
/// view.imageSource = .url(url)
/// ```
///
/// Assign ``imageSource`` last. A cached result resolves while the source is
/// being set, so callbacks assigned afterwards miss it.
///
/// When using inside `UICollectionViewCell`, call ``cancel()`` from
/// `prepareForReuse` and clear ``imageSource``.
@MainActor
public final class AsyncPaletteGraphicView: UIView {

    /// Controls the UIKit cross-fade applied when the resolved graphic
    /// appears for the first time (cache hits are never animated).
    public struct Transition: Equatable, Sendable {
        /// Duration of the cross-fade animation in seconds.
        public let duration: TimeInterval
        /// UIKit animation options applied to the transition.
        public let options: UIView.AnimationOptions

        private init(duration: TimeInterval, options: UIView.AnimationOptions) {
            self.duration = duration
            self.options = options
        }

        /// Standard 0.20 s cross-dissolve — the default.
        public static let normal: Self = .init(duration: 0.20, options: .transitionCrossDissolve)
        /// Slower 0.35 s cross-dissolve for emphasis.
        public static let slow: Self = .init(duration: 0.35, options: .transitionCrossDissolve)
        /// 0.50 s cross-dissolve for very deliberate reveals.
        public static let extraSlow: Self = .init(duration: 0.50, options: .transitionCrossDissolve)
    }

    // MARK: - Configuration

    /// The image to resolve into a palette. Setting this triggers an
    /// extraction unless the context (source + configuration + cacheKey) has not
    /// changed since the last load.
    public var imageSource: ImageSource? { didSet { reloadIfNeeded() } }

    /// The configuration forwarded to the palette extractor. Changing this re-triggers
    /// extraction when combined with a new effective context.
    public var extractionConfiguration: PaletteExtractor.Configuration = .init() { didSet { reloadIfNeeded() } }

    /// Rendering configuration applied to the inner `PaletteGraphicView`
    /// once a palette is resolved. Safe to mutate after resolution.
    public var configuration: PaletteGraphic.Configuration = .init() {
        didSet { applyConfigurationIfResolved() }
    }

    /// An alias for `configuration.swatchStrategy`. The last assignment wins.
    public var swatchStrategy: SwatchStrategy {
        get { configuration.swatchStrategy }
        set { configuration.swatchStrategy = newValue }
    }

    /// Cache consulted before starting an extraction. Set to `nil` to
    /// bypass caching entirely. Defaults to `PaletteCache.shared`.
    public var cache: PaletteCache? = .shared

    /// Caller-supplied stable key that enables cache deduplication for
    /// non-URL sources (`.data`, `.cgImage`). Setting this re-checks the
    /// cache and may trigger a reload.
    public var cacheKey: AnyHashable? { didSet { reloadIfNeeded() } }

    /// Cross-fade applied when the resolved graphic first appears.
    /// Set to `nil` to disable animation. Cache hits are never animated
    /// regardless of this value.
    public var transition: Transition? = .normal

    /// Custom placeholder shown during loading and on failure.
    /// Set to `nil` (default) to show a clear `UIView`.
    public var placeholderView: UIView? {
        didSet { swapPlaceholderIfNeeded(old: oldValue) }
    }

    /// Called on the main actor after successful palette resolution.
    public var onSuccess: ((Palette, SwatchMap) -> Void)?

    /// Called on the main actor when extraction fails (not on cancellation).
    public var onFailure: ((any Error) -> Void)?

    // MARK: - Internals

    let loader = AsyncPaletteGraphicLoader()
    private var graphicView: PaletteGraphicView?
    /// The placeholder currently in the hierarchy, if any.
    private var installedPlaceholder: UIView?
    private var defaultPlaceholder: UIView = {
        let v = UIView()
        v.backgroundColor = .clear
        return v
    }()

    // MARK: - Init

    /// Creates a view that shows its placeholder until ``imageSource`` is set.
    public override init(frame: CGRect) {
        super.init(frame: frame)
        installPlaceholder(defaultPlaceholder)
        bindLoader()
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("AsyncPaletteGraphicView does not support NSCoding")
    }

    // MARK: - Public API

    /// Force re-extraction even when source is unchanged. Use after the
    /// underlying image data changes in a way the source identity can't
    /// see (e.g., on-disk file rewrite at the same URL).
    public func reload() {
        guard let imageSource else { return }
        let context = ResolutionContext(
            image: imageSource, configuration: extractionConfiguration, cacheKey: cacheKey
        )
        loader.forceLoad(context: context, cache: cache)
        showPlaceholderIfLoading()
    }

    /// Cancel any in-flight palette extraction. Safe to call repeatedly.
    ///
    /// Call this from `UICollectionViewCell.prepareForReuse` before
    /// clearing ``imageSource`` to avoid stale callbacks.
    public func cancel() {
        loader.cancel()
    }

    // MARK: - Wiring

    private func bindLoader() {
        loader.onFailure = { [weak self] error in
            self?.showPlaceholder()
            self?.onFailure?(error)
        }
        loader.onSuccess = { [weak self] palette, swatches, fromCache in
            self?.handleSuccess(palette: palette, swatches: swatches, fromCache: fromCache)
            self?.onSuccess?(palette, swatches)
        }
    }

    private func reloadIfNeeded() {
        guard let imageSource else {
            loader.reset()
            showPlaceholder()
            return
        }
        let context = ResolutionContext(
            image: imageSource, configuration: extractionConfiguration, cacheKey: cacheKey
        )
        loader.load(context: context, cache: cache)
        showPlaceholderIfLoading()
    }

    private func showPlaceholderIfLoading() {
        if case .loading = loader.phase { showPlaceholder() }
    }

    private func showPlaceholder() {
        graphicView?.removeFromSuperview()
        graphicView = nil
        installPlaceholder(placeholderView ?? defaultPlaceholder)
    }

    private func handleSuccess(palette: Palette, swatches: SwatchMap, fromCache: Bool) {
        let resolved = PaletteGraphicView(
            palette: palette, swatches: swatches, configuration: configuration
        )
        resolved.translatesAutoresizingMaskIntoConstraints = false

        let swap = { [weak self] in
            guard let self else { return }
            self.graphicView?.removeFromSuperview()
            self.installedPlaceholder?.removeFromSuperview()
            self.installedPlaceholder = nil
            // Behind anything the caller added on top.
            self.insertSubview(resolved, at: 0)
            NSLayoutConstraint.activate([
                resolved.topAnchor.constraint(equalTo: self.topAnchor),
                resolved.bottomAnchor.constraint(equalTo: self.bottomAnchor),
                resolved.leadingAnchor.constraint(equalTo: self.leadingAnchor),
                resolved.trailingAnchor.constraint(equalTo: self.trailingAnchor)
            ])
            self.graphicView = resolved
        }

        if let transition, !fromCache {
            UIView.transition(
                with: self,
                duration: transition.duration,
                options: transition.options,
                animations: swap
            )
        } else {
            swap()
        }
    }

    private func applyConfigurationIfResolved() {
        graphicView?.configuration = configuration
    }

    private func installPlaceholder(_ view: UIView) {
        guard installedPlaceholder !== view || view.superview !== self else { return }
        // Only the previous placeholder leaves; other subviews belong to the caller.
        installedPlaceholder?.removeFromSuperview()
        installedPlaceholder = view
        view.translatesAutoresizingMaskIntoConstraints = false
        insertSubview(view, at: 0)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: topAnchor),
            view.bottomAnchor.constraint(equalTo: bottomAnchor),
            view.leadingAnchor.constraint(equalTo: leadingAnchor),
            view.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }

    private func swapPlaceholderIfNeeded(old: UIView?) {
        // Only swap visible placeholder; if a graphic is currently shown,
        // the new placeholder will be installed on the next loading transition.
        guard graphicView == nil else { return }
        installPlaceholder(placeholderView ?? defaultPlaceholder)
    }
}
#endif
