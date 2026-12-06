#if canImport(UIKit)
import MetalKit
import UIKit

/// A UIKit view that draws the same moving gradient as
/// ``AnimatedPaletteGraphic``.
///
/// The view renders with Metal and fills its bounds. Mask it to any shape
/// with `layer.cornerRadius` or a mask layer, like ``PaletteGraphicView``.
///
/// Honors Reduce Motion and Low Power Mode (holds a static frame) and pauses
/// while off-screen.
public final class AnimatedPaletteGraphicView: UIView {
    private let metalView = MTKView()
    private let renderer = AnimatedPaletteFlowRenderer()
    private var palette: Palette
    private var configuration: AnimatedPaletteGraphic.Configuration

    /// Creates an animated gradient view from a palette.
    public init(palette: Palette,
                configuration: AnimatedPaletteGraphic.Configuration = .init()) {
        self.palette = palette
        self.configuration = configuration
        super.init(frame: .zero)

        metalView.device = MTLCreateSystemDefaultDevice()
        metalView.framebufferOnly = true
        metalView.delegate = renderer
        metalView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(metalView)
        NSLayoutConstraint.activate([
            metalView.topAnchor.constraint(equalTo: topAnchor),
            metalView.bottomAnchor.constraint(equalTo: bottomAnchor),
            metalView.leadingAnchor.constraint(equalTo: leadingAnchor),
            metalView.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
        renderer.configure(view: metalView)
        applyConfiguration()

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(motionStateDidChange),
                           name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(motionStateDidChange),
                           name: Notification.Name.NSProcessInfoPowerStateDidChange, object: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Changes the palette, the configuration, or both. Arguments left out
    /// keep their current values.
    public func update(palette: Palette? = nil,
                       configuration: AnimatedPaletteGraphic.Configuration? = nil) {
        if let palette { self.palette = palette }
        if let configuration { self.configuration = configuration }
        applyConfiguration()
    }

    public override var isHidden: Bool {
        didSet { applyConfiguration() }
    }

    /// Whether the `MTKView` display link is stopped. Exposed for tests.
    var isRenderingPaused: Bool { metalView.isPaused }

    private var shouldFreeze: Bool {
        !configuration.isAnimated
            || UIAccessibility.isReduceMotionEnabled
            || ProcessInfo.processInfo.isLowPowerModeEnabled
            || window == nil
            || isHidden
    }

    private func applyConfiguration() {
        let frozen = shouldFreeze
        renderer.update(
            labColors: configuration.resolveLABColors(from: palette),
            speed: Float(configuration.speed.multiplier),
            frozen: frozen
        )
        // A frozen gradient never changes, so the display link stops and the
        // `MTKView` redraws the held frame only when asked to.
        metalView.isPaused = frozen
        metalView.enableSetNeedsDisplay = frozen
        if frozen { metalView.setNeedsDisplay() }
    }

    // `NSProcessInfoPowerStateDidChange` is posted off the main thread, so this
    // observer stays nonisolated and hops to the main actor itself.
    @objc private nonisolated func motionStateDidChange() {
        Task { @MainActor [weak self] in self?.applyConfiguration() }
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        applyConfiguration()   // pause when leaving the hierarchy, resume when re-added
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        // A paused `MTKView` does not redraw on its own after a resize.
        if metalView.isPaused { metalView.setNeedsDisplay() }
    }
}
#endif
