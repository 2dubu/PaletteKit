# Frequently Asked Questions

Answers to common questions about extracting colors, placeholders, color
spaces, and platform support.

## Which platforms does PaletteKit support?

iOS 17 and macOS 14 and later. Color extraction and ``ThumbnailMesh`` work on
both. ``PaletteGraphic``, ``AnimatedPaletteGraphic``, the async views, and
``PaletteCache`` need UIKit. ``PaletteMeshGraphic`` needs iOS 18.
``ThumbnailMeshGraphic`` draws with `MeshGradient` on iOS 18 and macOS 15, and
with a bitmap that looks the same on earlier systems. The optional
`PaletteKitInsights` product needs iOS 26 or macOS 26.

## How do I get the dominant color of an image?

```swift
let color = try await PaletteExtractor().dominantColor(from: .data(imageData))
```

See <doc:ImageColorExtraction> for `UIImage`, files, and photo pickers.

## Why is the dominant color not the one I expected?

The dominant color is the largest group of similar colors, which is often a
background. For the color that stands out, use a swatch:

```swift
let swatches = try await PaletteExtractor().swatches(from: .data(imageData))
let accent = swatches.color(for: .vibrant, fallback: .black)
```

<doc:ChoosingAnExtractionResult> compares the two.

## Why are there fewer colors than I asked for?

``PaletteExtractor/Configuration/maximumColorCount`` is an upper bound. An
image with fewer distinct colors returns fewer.

## Why is a swatch nil?

Each role accepts a range of lightness and a minimum colorfulness. A role is
`nil` when no color in the image is inside them. Read swatches through
``SwatchMap/color(for:fallback:)`` and ``SwatchMap/textColor(for:fallback:)``,
which take a fallback.

## Why did white disappear from my palette?

Near-white pixels are left out by default, because white backgrounds would
otherwise dominate product photos and scans. Set
``PaletteExtractor/Configuration/ignoresWhite`` to `false` to keep them. See
<doc:Options>.

## Does PaletteKit download images?

No. ``ImageSource/url(_:)`` reads a file. Download a remote image with your
networking code and pass the bytes as ``ImageSource/data(_:)``.

## Can I pass a UIImage or a SwiftUI Image?

Pass a `UIImage` directly to any ``PaletteExtractor`` method or to
``ThumbnailMesh``; its orientation is applied. A SwiftUI `Image` does not expose
its pixels; keep the data, file, `UIImage`, or `CGImage` it was made from, and
pass a `CGImage` as ``ImageSource/cgImage(_:)``.

## Is it safe to call from any thread?

Yes. ``PaletteExtractor`` holds no state and is `Sendable`, and so are its
results. Its methods are `async`, run away from the main actor, and stop when
the calling task is cancelled.

## Is the result the same every time?

Yes. The same image and configuration give the same palette on every run.
Results can differ slightly between OS versions, because the system decodes
and scales the image.

## Are Display P3 images supported?

A wide-gamut image is read in Display P3, so its saturated colors are measured
correctly. Results are returned in sRGB, and a color outside sRGB keeps its
hue and lightness and loses chroma. See <doc:ColorSpaces>.

## Does PaletteKit give me readable text colors?

``PaletteColor/textColor`` and ``Swatch/textColor`` return black or white,
whichever contrasts more with the color. The one returned always has a
contrast ratio of at least 4.5, the WCAG minimum for body text, because the
ratios against black and against white multiply to 21. It does not always
reach 7, the enhanced level; ``PaletteColor/contrast`` gives both ratios.

## How does a thumbnail mesh compare with BlurHash and ThumbHash?

All three describe an image in 20 to 30 bytes. BlurHash and ThumbHash decode
into a small bitmap that the app scales up. A ``ThumbnailMesh`` is drawn by the
system's mesh gradient at any size, with no bitmap to decode, and its colors
are fitted to the image by least squares. At 21 bytes it is level with
ThumbHash and closer to the image than BlurHash, and at 27 bytes it is closer
than both; <doc:ImagePlaceholders> has the numbers.

## Does PaletteKit use the GPU?

Not for extraction; see <doc:PerformanceTuning> for the measurements behind
that. ``AnimatedPaletteGraphic`` draws with Metal.

## How is PaletteKit related to color-thief and Android's Palette?

PaletteKit started as a Swift take on
[color-thief](https://github.com/lokesh/color-thief), and its swatch roles
come from Android's Palette library. Since version 3 it groups colors with a
different method, described in <doc:AlgorithmDeepDive>, so its palettes are
not meant to match either library's.

## How do I move from version 2?

See <doc:MigratingToPaletteKit3>.
