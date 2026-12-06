# Getting Started

Extract a palette from an image and use its colors in SwiftUI or UIKit.

## Overview

Add PaletteKit to your package or project with Swift Package Manager:

```swift
dependencies: [
    .package(url: "https://github.com/2dubu/PaletteKit", from: "3.0.0"),
]
```

Every extraction starts with a ``PaletteExtractor`` and an ``ImageSource``,
or with UIKit a `UIImage`.
The extractor holds no state, so create one wherever you need it.

### Extract a palette

```swift
import PaletteKit

let extractor = PaletteExtractor()
let palette = try await extractor.palette(from: .url(imageURL))

for color in palette {
    print(color.hex, color.proportion)
}
```

A ``Palette`` is a collection of ``PaletteColor`` values ordered from the most
common color to the least. By default it holds up to 10 colors. Each color
carries its share of the image and conversions you would otherwise write
yourself: ``PaletteColor/hex``, ``PaletteColor/hsl``, ``PaletteColor/oklch``,
``PaletteColor/contrast``, and ``PaletteColor/textColor``.

To ask for a different number of colors, pass a
``PaletteExtractor/Configuration``:

```swift
var configuration = PaletteExtractor.Configuration()
configuration.maximumColorCount = 5

let palette = try await extractor.palette(from: .url(imageURL), configuration: configuration)
```

### Extract the dominant color

```swift
let color = try await extractor.dominantColor(from: .data(imageData))
```

The dominant color is the first color of the palette, so it is the same value
as ``Palette/dominant`` for the same configuration.

### Extract swatches

Swatches answer a different question: not which colors are most common, but
which color suits a role in your interface.

```swift
let swatches = try await extractor.swatches(from: .cgImage(image))

if let vibrant = swatches.vibrant {
    print(vibrant.color.hex, vibrant.textColor.hex)
}
```

A ``SwatchMap`` has up to six swatches: vibrant, muted, dark vibrant, dark
muted, light vibrant, and light muted. A role is `nil` when the image has no
color that fits it, so a gray photo has no vibrant swatch. The lookups below
take a fallback for that case.

### Extract both at once

When you need a palette and swatches, ask for them together. The image is
decoded and read once:

```swift
let (palette, swatches) = try await extractor.paletteAndSwatches(from: .url(imageURL))
```

## Use the colors in SwiftUI

``PaletteColor`` conforms to `ShapeStyle`, so it goes wherever a color does:

```swift
VStack {
    Rectangle()
        .fill(palette.dominant ?? .black)
        .frame(height: 80)

    Text("Now Playing")
        .foregroundStyle(swatches.textColor(for: .vibrant, fallback: .white))
        .padding()
        .background(swatches.color(for: .vibrant, fallback: .black))
}
```

## Use the colors in UIKit

Create a `UIColor` from a ``PaletteColor``, or read ``PaletteColor/cgColor``
for a layer:

```swift
view.backgroundColor = UIColor(swatches.color(for: .vibrant, fallback: .black))
label.textColor = UIColor(swatches.textColor(for: .vibrant, fallback: .white))
layer.backgroundColor = palette.dominant?.cgColor
```

## Handle errors and cancellation

The extraction methods throw ``PaletteError`` when the image cannot be decoded,
has no pixels, or has no visible pixel at all, and when a configuration value
is out of range. They throw `CancellationError` when the calling task is
cancelled.

```swift
do {
    let palette = try await extractor.palette(from: .data(data))
    show(palette)
} catch let error as PaletteError {
    print(error)
} catch {
    // Cancelled.
}
```

## Next steps

- <doc:ChoosingAnExtractionResult> compares the three results.
- <doc:Options> describes every configuration value.
- <doc:ImageMeshPlaceholders> shows how to make a placeholder for an image.
- <doc:Card> and <doc:AsyncLoading> cover the palette graphics.
