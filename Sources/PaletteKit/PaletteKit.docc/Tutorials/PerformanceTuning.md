# Performance

Know what an extraction costs, what decides the cost, and how to measure it in
your app.

## Overview

Almost all of the time goes to decoding the image. After that, PaletteKit
reads at most 65,536 pixels with the default configuration, whatever the size
of the original. The numbers below are medians of seven runs in a Release
build, with the default configuration.

| Image | iPhone 12 mini | iPhone 18 Pro |
| --- | --- | --- |
| iPhone photo, HEIC, 12 MP | 4.6 ms | 2.2 ms |
| JPEG, 1 MP | 2.6 ms | 1.7 ms |
| JPEG, 12 MP | 9.5 ms | 5.1 ms |
| HEIC without a stored thumbnail, 12 MP | 56.1 ms | 39.1 ms |

Version 2.3.0 took 41.6 ms and 25.7 ms for the iPhone photos in the first
row.

## What decides the cost

**The format.** An iPhone photo carries a small thumbnail that PaletteKit
reads instead of the photo. A HEIC file without one, such as an image
re-encoded by another app, has to be decoded, and HEIC is slow to decode at
any size. JPEG decodes quickly at a reduced size.

**The source.** Pass ``ImageSource/data(_:)`` or ``ImageSource/url(_:)`` when
you can. A ``ImageSource/cgImage(_:)`` has already been decoded at full size
by whoever created it, and that cost is yours even though PaletteKit does not
see it.

**The size you ask for.** ``PaletteExtractor/Configuration/maximumPixelSize``
defaults to 256. Raising it costs decoding time and buys little: against the
palette of the full image, the palette at 256 pixels differs by 0.006 in
OKLab on average, where about 0.02 is the smallest difference people notice.
At 128 pixels the difference is 0.018, and at 512 it is 0.003.

## Extract once

``PaletteExtractor/paletteAndSwatches(from:configuration:)-(ImageSource,_)`` returns a palette
and swatches from one decode. Calling
``PaletteExtractor/palette(from:configuration:)-(ImageSource,_)`` and
``PaletteExtractor/swatches(from:configuration:)-(ImageSource,_)`` separately decodes the
image twice.

For lists, extract when the image arrives rather than when a cell appears, and
keep the result with your model. ``AsyncPaletteGraphic`` caches results for
you; see <doc:AsyncLoading>.

## Thumbnail meshes

Fitting a ``ThumbnailMesh`` costs about the same as an extraction, because it is
also dominated by decoding: 3.8 ms on an iPhone 12 mini and 2.1 ms on an
iPhone 18 Pro for a 1 MP JPEG. Fit a mesh once, when the image is created or
uploaded, and store its 27 bytes. Drawing a stored mesh needs no decoding.

## The GPU is not used

Earlier versions offered a Metal quantizer. Measured on an iPhone 18 Pro it
was about three times slower than the CPU for the pixel counts a default
extraction produces, it broke even near two million pixels, and it spent
about 114 ms compiling its shader on first use. On an iPhone 12 mini it was
slower at every size. Version 3 removed it.

## Measure in your app

PaletteKit emits signposts in the `com.paletteKit` subsystem, in the Points
of Interest category: `extract` around a whole extraction, with `decode` and
`scan` inside it. Record with the Points of Interest instrument to see them
on your own images.

To time a call in code, use a clock:

```swift
let clock = ContinuousClock()
let elapsed = try await clock.measure {
    _ = try await PaletteExtractor().palette(from: .data(data))
}
print(elapsed)
```

Measure on a device, in a Release build, with photos from your app. A
simulator decodes images with the Mac's hardware, and generated test images
decode faster than photographs.

`Examples/DeviceBench` in the repository runs these measurements on a
connected iPhone from the command line.
