#if canImport(UIKit)
import Foundation
import Testing
import UIKit
@testable import PaletteKit

@MainActor
@Suite("AnimatedPaletteGraphicView")
struct AnimatedPaletteGraphicViewTests {
    private static let palette = Palette(colors: [
        PaletteColor(r: 18, g: 58, b: 143),
        PaletteColor(r: 242, g: 194, b: 0),
    ], colorSpaceUsed: .sRGB)

    private static var systemAllowsMotion: Bool {
        !UIAccessibility.isReduceMotionEnabled && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    @Test("a power-state notification posted off the main thread does not trap")
    func powerStateNotificationOffMainThread() async {
        let view = AnimatedPaletteGraphicView(palette: Self.palette)
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                NotificationCenter.default.post(name: .NSProcessInfoPowerStateDidChange, object: nil)
                continuation.resume()
            }
        }
        await Task.yield()
        #expect(view.isRenderingPaused)
    }

    @Test(
        "rendering runs only while the view is visible in a window",
        .enabled { await AnimatedPaletteGraphicViewTests.systemAllowsMotion }
    )
    func pausesWhileNotVisible() {
        let view = AnimatedPaletteGraphicView(palette: Self.palette)
        #expect(view.isRenderingPaused)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        window.addSubview(view)
        #expect(!view.isRenderingPaused)

        view.isHidden = true
        #expect(view.isRenderingPaused)

        view.isHidden = false
        #expect(!view.isRenderingPaused)

        view.removeFromSuperview()
        #expect(view.isRenderingPaused)
    }

    @Test("a non-animated configuration pauses rendering in a window")
    func pausesWhenNotAnimated() {
        let view = AnimatedPaletteGraphicView(palette: Self.palette)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        window.addSubview(view)

        view.update(configuration: .init(isAnimated: false))

        #expect(view.isRenderingPaused)
    }
}
#endif
