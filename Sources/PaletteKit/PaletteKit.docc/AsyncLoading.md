# Loading palettes asynchronously

Use ``AsyncPaletteGraphic`` (SwiftUI) and ``AsyncPaletteGraphicView`` (UIKit)
to render palette-driven graphics directly from an image source — the
view extracts the palette internally and shows a placeholder while
loading.

## Overview

The synchronous v1.4 ``PaletteGraphic`` requires the caller to extract a
``Palette`` first:

```swift
let palette = try await PaletteExtractor().palette(from: .url(url))
PaletteGraphic(palette: palette, swatches: nil, configuration: .init())
```

The async wrappers fold the extraction, lifecycle, and placeholder
handling into a single view:

```swift
AsyncPaletteGraphic(image: .url(url)) {
    Color.gray.opacity(0.1)  // placeholder during loading and on failure
}
.frame(width: 320, height: 320)
.clipShape(RoundedRectangle(cornerRadius: 24))
```

## Phase-based usage

For telemetry, secondary UI composition, or custom error rendering, use
the phase-based init that mirrors `AsyncImage`:

```swift
AsyncPaletteGraphic(image: .url(url)) { phase in
    switch phase {
    case .empty, .loading:
        ProgressView()
    case .success(let palette, let swatches, _):
        HStack {
            PaletteGraphic(palette: palette, swatches: swatches, configuration: .init())
                .frame(width: 200, height: 200)
            VStack(alignment: .leading) {
                ForEach(palette.colors.prefix(5), id: \.hex) { color in
                    Circle().fill(Color(color)).frame(width: 16, height: 16)
                }
            }
        }
    case .failure(let error):
        Text(error.localizedDescription).foregroundStyle(.red)
    }
}
```

The phase init takes no `onFailure` callback — observe `.failure(_)`
directly in the closure.

## Caching

By default the views use ``PaletteCache/shared`` — a process-wide
``PaletteCache`` with `countLimit = 100`. URL-sourced extractions are
cached automatically; pass an explicit `cacheKey` to enable caching for
`.data(_:)` or `.cgImage(_:)` sources.

```swift
AsyncPaletteGraphic(
    image: .data(data),
    cache: .shared,
    cacheKey: AnyHashable(itemId)
) { Color.clear }
```

A cached result is reused only when the source, the extraction options, and
the `cacheKey` all match. The key supplements the source; it does not replace
it. Sources match as follows:

- `.url(_:)` matches by its absolute URL string.
- `.data(_:)` matches by its encoded bytes, so equal data matches even when it
  arrives in a new `Data` value.
- `.cgImage(_:)` matches only the same `CGImage` instance while it is alive.
  A newly decoded image is extracted again, even with the same `cacheKey`.

``AsyncPaletteGraphicView/reload()`` skips the cached result and replaces it
once the new extraction succeeds. If that extraction fails, the previous entry
is kept.

To bypass caching entirely, pass `cache: nil`. To clear, call
``PaletteCache/clear()``.

## Transitions

Successful resolutions cross-fade by default (``AsyncPaletteGraphicTransition/normal``,
0.20s). Override per subtree with the SwiftUI modifier:

```swift
NavigationStack { cardListView }
    .asyncPaletteGraphicTransition(.slow)
```

In UIKit, set ``AsyncPaletteGraphicView/transition`` directly:

```swift
asyncView.transition = .extraSlow
```

Cache hits skip the transition (sync resolution → no animation).

## Error handling

Errors are surfaced via the optional `onFailure` callback. The placeholder
remains visible.

```swift
AsyncPaletteGraphic(image: .url(url), onFailure: { Logger.shared.error($0) }) {
    Color.gray.opacity(0.1)
}
```

For UIKit, set ``AsyncPaletteGraphicView/onFailure`` directly.

## Topics

### Async views
- ``AsyncPaletteGraphic``
- ``AsyncPaletteGraphicView``

### Phase observation
- ``AsyncPaletteGraphicPhase``

### Cache
- ``PaletteCache``

### Transitions
- ``AsyncPaletteGraphicTransition``
