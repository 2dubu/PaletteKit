#if canImport(UIKit)
import Testing
import UIKit
@testable import PaletteKit

@MainActor
@Suite("Async palette lifecycle")
struct AsyncPaletteLifecycleTests {
    @Test("cancelled ordinary failure does not replace the next cached success")
    func cancelledFailureDoesNotReplaceSuccess() async throws {
        let extraction = StubExtraction(failures: .max, suspends: true)
        let cache = PaletteCache(countLimit: 4)
        let loader = AsyncPaletteGraphicLoader()
        loader.extract = extraction.closure
        let old = ResolutionContext(
            image: .cgImage(AsyncTestSupport.makeSolidImage(rgb: (180, 60, 40))),
            configuration: .init(),
            cacheKey: "old"
        )
        let next = ResolutionContext(
            image: .cgImage(AsyncTestSupport.makeSolidImage(rgb: (40, 60, 180))),
            configuration: .init(), cacheKey: "next"
        )
        let expected = AsyncTestSupport.makePalette(rgb: (40, 60, 180))
        cache.set(palette: expected, swatches: SwatchMap(), forKey: next.storageKey)
        var failures = 0
        loader.onFailure = { _ in failures += 1 }
        loader.load(context: old, cache: cache)
        do {
            try await AsyncTestSupport.nextEvent(from: extraction.started, waitingFor: "suspended extraction")
            let oldTask = try #require(loader.cancel())
            loader.load(context: next, cache: cache)
            await extraction.resume()
            await oldTask.value
            #expect(failures == 0)
            guard case .success(let palette, _, true) = loader.phase else {
                Issue.record("cancelled request replaced the next cached success")
                return
            }
            #expect(palette.colors.map(\.rgb) == expected.colors.map(\.rgb))
        } catch {
            let task = loader.cancel()
            await extraction.resume()
            await task?.value
            throw error
        }
    }

    @Test("cancellation during extraction cannot publish or cache")
    func cancelDuringExtraction() async throws {
        let extraction = StubExtraction(suspends: true)
        let cache = PaletteCache(countLimit: 4)
        let context = ResolutionContext(
            image: .cgImage(AsyncTestSupport.makeSolidImage(rgb: (180, 60, 40))),
            configuration: .init(),
            cacheKey: AnyHashable("cancelled")
        )
        let loader = AsyncPaletteGraphicLoader()
        loader.extract = extraction.closure
        var successCount = 0
        var failureCount = 0
        loader.onSuccess = { _, _, _ in successCount += 1 }
        loader.onFailure = { _ in failureCount += 1 }
        loader.load(context: context, cache: cache)
        do {
            try await AsyncTestSupport.nextEvent(from: extraction.started, waitingFor: "the suspended extraction")
            let cancelled = try #require(loader.cancel())
            await extraction.resume()
            await cancelled.value

            #expect(successCount == 0)
            #expect(failureCount == 0)
            #expect(cache.entry(forKey: context.storageKey) == nil)
            guard case .loading = loader.phase else {
                Issue.record("cancelled load changed phase")
                return
            }
        } catch {
            let cancelled = loader.cancel()
            await extraction.resume()
            await cancelled?.value
            throw error
        }
    }

    @Test("cancelled context can start again")
    func cancelledContextCanRestart() async throws {
        let loader = AsyncPaletteGraphicLoader()
        let context = ResolutionContext(
            image: .cgImage(AsyncTestSupport.makeSolidImage(rgb: (180, 60, 40))),
            configuration: .init(), cacheKey: nil
        )
        let (events, continuation) = AsyncStream<Void>.makeStream()
        loader.onSuccess = { _, _, _ in continuation.yield(); continuation.finish() }
        loader.onFailure = { _ in continuation.finish() }
        loader.load(context: context, cache: nil)
        let cancelled = loader.cancel()
        loader.load(context: context, cache: nil)
        try await AsyncTestSupport.nextEvent(from: events, waitingFor: "restarted context")
        await cancelled?.value
        guard case .success = loader.phase else {
            Issue.record("restarted context did not resolve")
            return
        }
    }

    @Test("UIKit keeps a resolved graphic when cancel is followed by the same source")
    func cancelKeepsResolvedGraphic() async throws {
        let view = AsyncPaletteGraphicView(frame: .zero)
        view.cache = nil
        view.transition = nil
        let image = AsyncTestSupport.makeSolidImage(rgb: (180, 60, 40))
        try await resolve(view, image: image)
        let graphic = try #require(view.subviews.first { $0 is PaletteGraphicView })

        view.cancel()
        view.imageSource = .cgImage(image)

        #expect(view.subviews.contains { $0 === graphic })
    }

    @Test("UIKit shows placeholder after clearing, while loading, and after failure")
    func placeholderFollowsSourceLifecycle() async throws {
        let view = AsyncPaletteGraphicView(frame: .zero)
        view.cache = nil
        view.transition = nil
        let placeholder = UIView()
        view.placeholderView = placeholder
        let image = AsyncTestSupport.makeSolidImage(rgb: (180, 60, 40))
        try await resolve(view, image: image)
        #expect(view.subviews.contains { $0 is PaletteGraphicView })

        view.imageSource = nil
        #expect(view.subviews == [placeholder])
        try await resolve(view, image: image)
        #expect(view.subviews.contains { $0 is PaletteGraphicView })

        let extraction = StubExtraction(failures: .max, suspends: true)
        let (failures, failureContinuation) = AsyncStream<Void>.makeStream()
        view.onFailure = { _ in failureContinuation.yield(); failureContinuation.finish() }
        view.loader.extract = extraction.closure
        view.extractionConfiguration = .init(maximumColorCount: 5)
        #expect(view.subviews == [placeholder])
        do {
            try await AsyncTestSupport.nextEvent(from: extraction.started, waitingFor: "replacement load")
            await extraction.resume()
            try await AsyncTestSupport.nextEvent(from: failures, waitingFor: "replacement failure")
            #expect(view.subviews == [placeholder])
        } catch {
            view.cancel()
            await extraction.resume()
            throw error
        }
    }

    @Test("UIKit success callback can clear the source without restoring the completed graphic")
    func callbackCanClearSource() async throws {
        let view = AsyncPaletteGraphicView(frame: .zero)
        view.cache = nil
        view.transition = nil
        let placeholder = UIView()
        view.placeholderView = placeholder
        let (events, continuation) = AsyncStream<Void>.makeStream()
        view.onSuccess = { _, _ in
            #expect(view.subviews.contains { $0 is PaletteGraphicView })
            view.imageSource = nil
            continuation.yield()
            continuation.finish()
        }
        view.onFailure = { _ in continuation.finish() }
        view.imageSource = .cgImage(AsyncTestSupport.makeSolidImage(rgb: (180, 60, 40)))
        try await AsyncTestSupport.nextEvent(from: events, waitingFor: "success callback")
        #expect(view.imageSource == nil)
        #expect(view.subviews == [placeholder])
    }

    @Test("UIKit failure callback can retry the same source")
    func failureCallbackCanRetrySameSource() async throws {
        let view = AsyncPaletteGraphicView(frame: .zero)
        view.cache = nil
        view.transition = nil
        let image = ImageSource.cgImage(AsyncTestSupport.makeSolidImage(rgb: (180, 60, 40)))
        view.loader.extract = StubExtraction(failures: 1).closure
        let (events, continuation) = AsyncStream<Void>.makeStream()
        var failures = 0
        view.onFailure = { _ in
            failures += 1
            #expect(!view.subviews.contains { $0 is PaletteGraphicView })
            if failures == 1 { view.imageSource = image }
            else { continuation.finish() }
        }
        view.onSuccess = { _, _ in continuation.yield(); continuation.finish() }
        view.imageSource = image
        try await AsyncTestSupport.nextEvent(from: events, waitingFor: "retry after failure")
        #expect(failures == 1)
        #expect(view.subviews.contains { $0 is PaletteGraphicView })
    }

    private func resolve(_ view: AsyncPaletteGraphicView, image: CGImage) async throws {
        let (events, continuation) = AsyncStream<Void>.makeStream()
        view.onSuccess = { _, _ in continuation.yield(); continuation.finish() }
        view.onFailure = { _ in continuation.finish() }
        view.imageSource = .cgImage(image)
        try await AsyncTestSupport.nextEvent(from: events, waitingFor: "view resolution")
    }
}
#endif
