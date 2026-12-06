# Loading Palette Graphics from an Image

Let a view extract the palette, cache it, and show a placeholder until the
graphic is ready.

## Overview

``PaletteGraphic`` draws from a palette you already have. When you start from
an image, ``AsyncPaletteGraphic`` in SwiftUI and ``AsyncPaletteGraphicView``
in UIKit do the extraction for you:

```swift
AsyncPaletteGraphic(image: .url(url)) {
    Color.gray.opacity(0.1)   // shown while loading and on failure
}
.frame(width: 320, height: 320)
.clipShape(RoundedRectangle(cornerRadius: 24))
```

The view extracts away from the main actor, cancels the extraction when the
view goes away or its image changes, and keeps the result in a cache.

## Or do it in two steps

The async views are a convenience. Extraction usually takes a few
milliseconds, so extracting in a task and drawing the result is often all you
need:

```swift
struct Card: View {
    let imageData: Data
    @State private var palette: Palette?

    var body: some View {
        ZStack {
            if let palette {
                PaletteGraphic(palette: palette)
            } else {
                Color.gray.opacity(0.1)
            }
        }
        .task(id: imageData) {
            do {
                palette = try await PaletteExtractor().palette(from: .data(imageData))
            } catch is CancellationError {
                // A newer image replaced this one; its task sets the palette.
            } catch {
                palette = nil
            }
        }
    }
}
```

Use the async views when you want the cache and the cross-fade handled for
you.

## Draw each phase yourself

Like `AsyncImage`, the view has a form that hands you each
``AsyncPaletteGraphicPhase``, for your own loading and error states or for
views that use the palette beside the graphic:

```swift
AsyncPaletteGraphic(image: .url(url)) { phase in
    switch phase {
    case .empty, .loading:
        ProgressView()
    case .success(let palette, let swatches, _):
        VStack {
            PaletteGraphic(palette: palette, swatches: swatches)
            Text("Now Playing")
                .foregroundStyle(swatches.textColor(for: .darkMuted, fallback: .white))
        }
    case .failure(let error):
        Text(String(describing: error))
    }
}
```

The third value of `.success` tells you whether the result came from the
cache.

## Use it in UIKit

```swift
let graphicView = AsyncPaletteGraphicView(frame: .zero)
graphicView.placeholderView = placeholder
graphicView.onSuccess = { palette, swatches in
    titleLabel.textColor = UIColor(swatches.textColor(for: .vibrant, fallback: .white))
}
graphicView.imageSource = .url(url)
```

Assign ``AsyncPaletteGraphicView/imageSource`` last. A cached result resolves
while the source is being set, so a callback assigned afterward misses it.

In a reusable cell, call ``AsyncPaletteGraphicView/cancel()`` from
`prepareForReuse()` and set the image source to `nil`.

## Caching

Both views use ``PaletteCache/shared`` unless you pass another cache or `nil`.
A result is reused when the image source, the extraction configuration, and
the cache key all match:

- A ``ImageSource/url(_:)`` source is cached by its URL.
- A ``ImageSource/data(_:)`` or ``ImageSource/cgImage(_:)`` source is cached
  only when you pass a `cacheKey`, such as the identifier of the item the
  image belongs to. Data matches by its bytes; a `CGImage` matches only the
  same instance while it is alive.

```swift
AsyncPaletteGraphic(image: .data(data), cacheKey: AnyHashable(item.id))
```

A cached result appears in the view's first frame, without a placeholder and
without animation.

``AsyncPaletteGraphicView/reload()`` extracts again and replaces the cached
result when the new extraction succeeds. ``PaletteCache/removeAll()`` empties a
cache. The cache also empties itself under memory pressure.

## Transitions

A newly extracted graphic cross-fades from the placeholder in 0.2 seconds.
Change the transition for a subtree in SwiftUI:

```swift
List { rows }
    .asyncPaletteGraphicTransition(.slow)
```

Pass `nil` to turn it off. In UIKit, set
``AsyncPaletteGraphicView/transition``.

## Failures

The placeholder stays when an extraction fails. To hear about it, pass
`onFailure` to the simple form, read the `.failure` phase in the phase form,
or set ``AsyncPaletteGraphicView/onFailure``. Cancellation is not reported as
a failure.

```swift
AsyncPaletteGraphic(image: .url(url), onFailure: { error in
    logger.error("Palette extraction failed: \(error)")
}) {
    Color.gray.opacity(0.1)
}
```

## Configure the extraction

Both views take a ``PaletteExtractor/Configuration`` as
`extractionConfiguration`. See <doc:Options>.
