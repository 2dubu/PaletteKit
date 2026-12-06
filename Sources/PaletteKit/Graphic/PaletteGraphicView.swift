#if canImport(UIKit)
import Foundation
import UIKit

/// A UIKit view that draws the same gradient as ``PaletteGraphic``.
///
/// The view renders into its layer's contents and hosts no SwiftUI. Set
/// ``palette``, ``swatches``, or ``configuration`` at any time, and the view
/// renders again on its next layout pass.
///
/// ```swift
/// let view = PaletteGraphicView(
///     palette: palette,
///     swatches: swatches,
///     configuration: .init(direction: .linear, colorCount: .three)
/// )
/// view.translatesAutoresizingMaskIntoConstraints = false
/// container.addSubview(view)
/// // …pin with constraints…
/// ```
@MainActor
public final class PaletteGraphicView: UIView {
    /// The palette the gradient colors come from.
    public var palette: Palette {
        didSet { setNeedsRender() }
    }

    /// The swatches that anchor the gradient, or `nil` to use the palette alone.
    public var swatches: SwatchMap? {
        didSet { setNeedsRender() }
    }

    /// The style of the gradient.
    public var configuration: PaletteGraphic.Configuration {
        didSet { setNeedsRender() }
    }

    private var lastRenderedSize: CGSize = .zero
    private var lastRenderedScale: CGFloat = 0

    /// Creates a graphic from a palette, optionally using classified swatches.
    /// Omit `swatches` to choose gradient colors directly from the palette.
    public init(
        palette: Palette,
        swatches: SwatchMap? = nil,
        configuration: PaletteGraphic.Configuration = .init()
    ) {
        self.palette = palette
        self.swatches = swatches
        self.configuration = configuration
        super.init(frame: .zero)
        backgroundColor = .clear
        layer.contentsGravity = .resize
        isOpaque = false

        registerForTraitChanges([UITraitDisplayScale.self]) { (view: PaletteGraphicView, _) in
            view.setNeedsRender()
        }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("PaletteGraphicView does not support NSCoding")
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        renderIfNeeded()
    }

    /// Renders the graphic into an image the size of the view's bounds.
    ///
    /// - Parameter scale: The number of pixels per point, or `nil` to use
    ///   the view's display scale. Values below `1`, which a view outside a
    ///   window can report, are raised to `1`.
    /// - Returns: The image, or `nil` when it cannot be rendered.
    public func makeImage(scale: CGFloat? = nil) -> UIImage? {
        let resolvedScale = max(scale ?? traitCollection.displayScale, 1)
        let pixelSize = CGSize(
            width: max(bounds.width * resolvedScale, 1),
            height: max(bounds.height * resolvedScale, 1)
        )
        guard let cg = PaletteGraphicRenderer.makeCGImage(
            palette: palette, swatches: swatches,
            configuration: configuration, pixelSize: pixelSize
        ) else { return nil }
        return UIImage(cgImage: cg, scale: resolvedScale, orientation: .up)
    }

    private func setNeedsRender() {
        lastRenderedSize = .zero
        setNeedsLayout()
    }

    private func renderIfNeeded() {
        let scale = traitCollection.displayScale
        let pixelSize = CGSize(
            width: max(bounds.width * scale, 1),
            height: max(bounds.height * scale, 1)
        )
        guard pixelSize.width > 0, pixelSize.height > 0 else { return }
        guard pixelSize != lastRenderedSize || scale != lastRenderedScale else { return }

        if let cg = PaletteGraphicRenderer.makeCGImage(
            palette: palette, swatches: swatches,
            configuration: configuration, pixelSize: pixelSize
        ) {
            layer.contents = cg
            layer.contentsScale = scale
            lastRenderedSize = pixelSize
            lastRenderedScale = scale
        }
    }
}
#endif
