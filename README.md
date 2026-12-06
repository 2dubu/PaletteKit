<img src="https://github.com/user-attachments/assets/95a7bc65-5171-4542-944e-af88788507c8" alt="palettekit" style="width: 100%; max-width: 100%; height: auto; display: block;" />

# PaletteKit

[![Swift](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2F2dubu%2FPaletteKit%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/2dubu/PaletteKit)
[![Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2F2dubu%2FPaletteKit%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/2dubu/PaletteKit)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

Extract color palettes from images in Swift, and show a placeholder that looks
like the image while it loads.

- **Palettes, dominant colors, and swatches**, grouped by how similar colors
  look to people.
- **Fast.** A 12-megapixel photo takes 2 to 5 ms on an iPhone.
- **Image placeholders.** `ThumbnailMesh` stores an image's colors in 27
  bytes, small enough to send along with the image's URL, and draws them as a
  smooth gradient.

<p align="center">
  <img src=".github/assets/placeholder-comparison.webp" width="100%" alt="Three photos next to their ThumbnailMesh, ThumbHash, and BlurHash placeholders" />
</p>

## Installation

```swift
// Package.swift
dependencies: [
    .package(url: "https://github.com/2dubu/PaletteKit", from: "3.1.0"),
]
```

iOS 17+ and macOS 14+, with Xcode 16 or later. No dependencies, and it works
in both Swift 5 and Swift 6 language modes. Extraction and `ThumbnailMesh`
work on both platforms; the palette graphic views need UIKit.

## Extract colors

```swift
import PaletteKit

let extractor = PaletteExtractor()
let (palette, swatches) = try await extractor.paletteAndSwatches(from: .data(imageData))

palette.dominant                 // the most common color
for color in palette {           // up to 10 colors, most common first
    print(color.hex, color.proportion)
}
swatches.vibrant?.color          // the most vivid color, or nil if none fits
```

<p align="center">
  <img src=".github/assets/extraction-dots.webp" width="80%" alt="Three photos, each with the six swatch colors extracted from it" />
</p>

Pass the image as `.data`, `.url` (a file URL), or `.cgImage`, or pass a
`UIImage` directly. `PaletteColor` works as a SwiftUI `ShapeStyle`, converts
to `UIColor` and `CGColor`, and carries `hex`, `oklch`, `contrast`, and a
readable `textColor`:

```swift
Text("Now Playing")
    .foregroundStyle(swatches.textColor(for: .vibrant, fallback: .white))
    .background(swatches.color(for: .vibrant, fallback: .black))
```

To change the number of colors, which pixels are skipped, or the size an image
is read at, pass a `PaletteExtractor.Configuration`. See
[Configuring an Extraction](https://swiftpackageindex.com/2dubu/PaletteKit/documentation/palettekit/options).

## Show a placeholder while an image loads

`ThumbnailMesh` describes an image as a small grid of colors that blends into
a smooth picture. Create it once, when the image is uploaded, and store its
bytes next to the image's URL.

```swift
// When the image is uploaded
let bytes = try await ThumbnailMesh(fitting: .data(imageData)).data    // 27 bytes

// When the image is shown
let mesh = ThumbnailMesh(data: photo.meshData)    // nil if the bytes are not a mesh

AsyncImage(url: photo.url) { image in
    image.resizable()
} placeholder: {
    if let mesh { ThumbnailMeshGraphic(mesh) }
}
.aspectRatio(photo.aspectRatio, contentMode: .fit)
```

At 27 bytes, the mesh is closer to the original than a 21-byte ThumbHash on 94
of 100 test photos. See
[Showing a Placeholder While an Image Loads](https://swiftpackageindex.com/2dubu/PaletteKit/documentation/palettekit/imageplaceholders)
for smaller sizes and UIKit.

## Draw graphics from a palette

For a decorative background in an image's colors, pass the palette to a
graphic view:

```swift
PaletteGraphic(palette: palette, swatches: swatches)
    .frame(width: 320, height: 320)
    .clipShape(RoundedRectangle(cornerRadius: 24))
```

| | SwiftUI | UIKit |
| --- | --- | --- |
| Gradient with film grain | `PaletteGraphic` | `PaletteGraphicView` |
| Mesh gradient (iOS 18) | `PaletteMeshGraphic` | |
| Moving gradient | `AnimatedPaletteGraphic` | `AnimatedPaletteGraphicView` |
| Extraction and gradient in one view | `AsyncPaletteGraphic` | `AsyncPaletteGraphicView` |

<p align="center">
  <img src="https://github.com/user-attachments/assets/fd0f7b6b-25c6-4141-8ffb-52b25f7ed6f7" width="23%" alt="Demo: palette extraction (photo 1)" />
  <img src="https://github.com/user-attachments/assets/70df6fbb-95c2-4d2b-a012-5771b8f85246" width="23%" alt="Demo: PaletteGraphic Lab (photo 1)" />
  <img src="https://github.com/user-attachments/assets/8943b285-579e-445f-a871-18f80cafa781" width="23%" alt="Demo: palette extraction (photo 2)" />
  <img src="https://github.com/user-attachments/assets/cea20157-7b8b-4c17-acb4-2d7edf2c220d" width="23%" alt="Demo: PaletteGraphic Lab (photo 2)" />
</p>
<p align="center">
  <em>Demo app: palette extraction and <code>PaletteGraphic</code>, on two photos</em>
</p>

The optional `PaletteKitInsights` product (iOS 26, macOS 26) names a palette
and writes a one-sentence summary with the on-device language model.

## Performance

Time to extract a palette with the default settings:

| | iPhone 12 mini | iPhone 18 Pro |
| --- | --- | --- |
| iPhone photo, HEIC, 12 MP | 4.6 ms | 2.2 ms |
| JPEG, 1 MP | 2.6 ms | 1.7 ms |
| JPEG, 12 MP | 9.5 ms | 5.1 ms |

Measured in a Release build.
[How Extraction Works](https://swiftpackageindex.com/2dubu/PaletteKit/documentation/palettekit/algorithmdeepdive)
explains each step.

## Documentation and examples

- [Documentation](https://swiftpackageindex.com/2dubu/PaletteKit/documentation/palettekit)
  on Swift Package Index.
- [Migrating to PaletteKit 3](https://swiftpackageindex.com/2dubu/PaletteKit/documentation/palettekit/migratingtopalettekit3)
  for code written against version 2, and [CHANGELOG.md](./CHANGELOG.md) for
  what changed in each release.
- `Examples/PaletteKitDemo` is a SwiftUI app that picks a photo and shows its
  palette, swatches, placeholder, and graphics. Run `make demo-app`.

## Contributing

Contributions are welcome. See [CONTRIBUTING.md](./CONTRIBUTING.md).

## Credits

[color-thief](https://github.com/lokesh/color-thief) by Lokesh Dhakar is where
PaletteKit began. The swatch roles come from Android's Palette library, the
extraction builds on Xiaolin Wu's quantizer and Björn Ottosson's OKLab, and the
moving gradient's motion comes from
[ColorfulX](https://github.com/Lakr233/ColorfulX). BlurHash and ThumbHash set
the bar for image placeholders.

The example photos are CC0 photos from PxHere:
[tulip field](https://pxhere.com/en/photo/823434),
[vintage cars](https://pxhere.com/en/photo/756539), and
[kingfisher](https://pxhere.com/en/photo/1264621).

## License

PaletteKit is available under the MIT license. See [LICENSE](./LICENSE).
