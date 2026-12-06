<img src="https://github.com/user-attachments/assets/95a7bc65-5171-4542-944e-af88788507c8" alt="palettekit" style="width: 100%; max-width: 100%; height: auto; display: block;" />

# PaletteKit

[![Swift](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2F2dubu%2FPaletteKit%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/2dubu/PaletteKit)
[![Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2F2dubu%2FPaletteKit%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/2dubu/PaletteKit)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

Extract color palettes from images in Swift, and show a 27-byte gradient
placeholder while an image loads.

- **Palettes, dominant colors, and swatches.** Colors are grouped in OKLab, so
  a palette holds the colors a person would name.
- **Fast.** A default extraction of a 12-megapixel iPhone photo takes 2 ms on
  an iPhone 18 Pro and 5 ms on an iPhone 12 mini.
- **Image placeholders.** `ImageMesh` fits a mesh gradient to an image by
  least squares. It travels as 21 to 27 bytes and is drawn by the system at
  any size.
- **Palette graphics.** Gradients with film grain, mesh gradients, and moving
  gradients for SwiftUI and UIKit.
- **Swift 6.** The extractor and its results are `Sendable`, and every
  extraction is `async` and cancellable. No dependencies.

<p align="center">
  <img src="https://github.com/user-attachments/assets/fd0f7b6b-25c6-4141-8ffb-52b25f7ed6f7" width="23%" alt="Demo: palette extraction (photo 1)" />
  <img src="https://github.com/user-attachments/assets/70df6fbb-95c2-4d2b-a012-5771b8f85246" width="23%" alt="Demo: PaletteGraphic Lab (photo 1)" />
  <img src="https://github.com/user-attachments/assets/8943b285-579e-445f-a871-18f80cafa781" width="23%" alt="Demo: palette extraction (photo 2)" />
  <img src="https://github.com/user-attachments/assets/cea20157-7b8b-4c17-acb4-2d7edf2c220d" width="23%" alt="Demo: PaletteGraphic Lab (photo 2)" />
</p>
<p align="center">
  <em>Demo app: palette extraction → PaletteGraphic, on two different photos</em>
</p>

<p align="center">
  <img src="https://github.com/user-attachments/assets/1871e261-3020-493a-8f53-b4efb8e37461" width="23%" alt="Demo: palette extraction (photo 3)" />
  <img src="https://github.com/user-attachments/assets/924c5e91-26cc-4b47-ba60-232ee4892168" width="23%" alt="Demo: PaletteGraphic Lab (photo 3)" />
  <img src="https://github.com/user-attachments/assets/062b0f1a-c86c-46d6-afae-4db00fc57c5b" width="23%" alt="Demo: PaletteGraphic Lab (photo 3)" />
</p>
<p align="center">
  <em>Demo app: palette extraction → MeshGraphic & AnimatedGraphic</em>
</p>

## Install

```swift
// Package.swift
dependencies: [
    .package(url: "https://github.com/2dubu/PaletteKit", from: "2.3.1"),
]
```

iOS 17 and macOS 14 or later, with Xcode 16 or later. Your app can stay in
Swift 5 language mode. Extraction and `ImageMesh` work on both platforms; the
graphic views need UIKit.

Coming from version 2? See
[Migrating to PaletteKit 3](https://swiftpackageindex.com/2dubu/PaletteKit/documentation/palettekit/migratingtopalettekit3).

## Extract colors

```swift
import PaletteKit

let extractor = PaletteExtractor()
let (palette, swatches) = try await extractor.paletteAndSwatches(from: .data(imageData))

palette.dominant                 // the most common color
for color in palette {           // up to 10 colors, most common first
    print(color.hex, color.proportion)
}
swatches.vibrant?.color          // a color for a role, or nil if none fits
```

`palette(from:)`, `dominantColor(from:)`, and `swatches(from:)` return one
result each. An image can be `.data`, `.url` for a file, or `.cgImage`.

### Use the colors

`PaletteColor` is a SwiftUI `ShapeStyle`, converts to `UIColor` and `CGColor`,
and carries `hex`, `hsl`, `oklch`, `contrast`, and a readable `textColor`.

```swift
// SwiftUI
Text("Now Playing")
    .foregroundStyle(swatches.textColor(for: .vibrant, fallback: .white))
    .background(swatches.color(for: .vibrant, fallback: .black))

// UIKit
view.backgroundColor = UIColor(palette.dominant ?? .black)
label.textColor = UIColor(swatches.textColor(for: .vibrant, fallback: .white))
```

### Configure

```swift
var configuration = PaletteExtractor.Configuration()
configuration.maximumColorCount = 5      // default 10
configuration.ignoresWhite = false       // default true
configuration.maximumPixelSize = 512     // default 256; nil reads every pixel

let palette = try await extractor.palette(from: source, configuration: configuration)
```

| Property | Default | Meaning |
| --- | --- | --- |
| `maximumColorCount` | `10` | The most colors a palette holds, from 1 through 256 |
| `ignoresWhite` | `true` | Leave out near-white pixels |
| `whiteThreshold` | `250` | A pixel is white when all three channels exceed this |
| `alphaThreshold` | `125` | The lowest alpha a pixel needs to count |
| `minimumSaturation` | `0` | The lowest HSV saturation a pixel needs to count |
| `fallbackStrategy` | `.relax` | Loosen the filters when they leave no pixels, or `.fail` to throw |
| `maximumPixelSize` | `256` | The longest edge the image is read at |

## Show a placeholder while an image loads

`ImageMesh` describes an image as a small grid of colors that the system's
mesh gradient blends into a smooth picture. Fit it once, when the image is
created or uploaded, and send its bytes along with the image's URL.

```swift
// When the image is created
let mesh = try await ImageMesh(fitting: .data(imageData))
let bytes = mesh.data            // 27 bytes; ImageMesh is also Codable

// When the image is shown
AsyncImage(url: photo.url) { image in
    image.resizable()
} placeholder: {
    ImageMeshPlaceholder(photo.mesh)
}
.aspectRatio(photo.aspectRatio, contentMode: .fit)
```

`ImageMeshPlaceholder` draws with `MeshGradient` on iOS 18 and macOS 15, and
with a small bitmap that looks the same on earlier systems.
`ImageMesh.makeCGImage(width:height:)` gives UIKit and Core Animation the same
picture.

How closely each placeholder reproduces the image, as PSNR (higher is closer):

| Images | BlurHash, 22 bytes | ThumbHash, 21 bytes | `ImageMesh`, 21 bytes | `ImageMesh`, 27 bytes |
| --- | --- | --- | --- | --- |
| CQ100 (100 images) | 13.26 dB | 14.09 dB | 14.22 dB | 14.57 dB |
| Kodak (24 images) | not measured | 17.87 dB | 17.84 dB | 18.24 dB |

## Draw graphics from a palette

```swift
PaletteGraphic(palette: palette, swatches: swatches, configuration: .init(
    direction: .linear,
    colorCount: .three,
    swatchStrategy: .vibrant,
    grain: .standard
))
.frame(width: 320, height: 320)
.clipShape(RoundedRectangle(cornerRadius: 24))
```

| | SwiftUI | UIKit |
| --- | --- | --- |
| Gradient with film grain | `PaletteGraphic` | `PaletteGraphicView` |
| The same, starting from an image | `AsyncPaletteGraphic` | `AsyncPaletteGraphicView` |
| Mesh gradient (iOS 18) | `PaletteMeshGraphic` | |
| Moving gradient | `AnimatedPaletteGraphic` | `AnimatedPaletteGraphicView` |

`AsyncPaletteGraphic` extracts the palette for you, caches it, and shows a
placeholder until it is ready:

```swift
AsyncPaletteGraphic(image: .url(url)) {
    Color.gray.opacity(0.1)
}
.frame(width: 320, height: 320)
```

`AnimatedPaletteGraphic` holds a still frame when Reduce Motion or Low Power
Mode is on and stops drawing while it is off screen. For an image to share,
call `makeImage(size:scale:)` on a graphic.

## Name a palette

The optional `PaletteKitInsights` product (iOS 26, macOS 26) names a palette
and writes a one-sentence summary with the on-device language model.

```swift
import PaletteKitInsights

let generator = PaletteInsightsGenerator()
guard generator.isAvailable, generator.supportsLocale() else { return }

let insights = try await generator.insights(for: palette, guidance: "warm and nostalgic")
insights.name      // for example, "Faded Coastline"
insights.summary   // one sentence in the device language
```

## How it works

1. **Decode small.** The image is decoded at a fraction of its size and drawn
   once to a longest edge of 256 pixels, with its EXIF orientation applied. An
   iPhone HEIC is read from the thumbnail stored in the file.
2. **Count.** Every pixel is added to a histogram that keeps the true mean of
   each bin.
3. **Divide.** In OKLab, the colors are divided by whichever cut lowers the
   squared error most, the criterion of Wu's quantizer, until there are as
   many groups as colors requested.
4. **Read out.** Each group's mean becomes a color in sRGB. A Display P3 color
   outside sRGB keeps its hue and lightness and loses chroma.

Against version 2.3.0, the average error between an image and its 10-color
palette is 24% lower on the CQ100 images and 28% lower on the Kodak images.

| Default extraction | iPhone 12 mini | iPhone 18 Pro |
| --- | --- | --- |
| iPhone photo, HEIC, 12 MP | 4.6 ms (was 41.6 ms) | 2.0 ms (was 25.7 ms) |
| JPEG, 1 MP | 2.7 ms (was 15.7 ms) | 1.7 ms (was 7.4 ms) |
| JPEG, 12 MP | 9.4 ms (was 21.2 ms) | 5.0 ms (was 10.0 ms) |

The times are medians of seven runs in a Release build, and "was" is version
2.3.0. `Examples/DeviceBench` repeats the measurements on a connected iPhone.

## Documentation

The [documentation](https://swiftpackageindex.com/2dubu/PaletteKit/documentation/palettekit)
on Swift Package Index has guides for
[getting started](https://swiftpackageindex.com/2dubu/PaletteKit/documentation/palettekit/gettingstarted),
[configuration](https://swiftpackageindex.com/2dubu/PaletteKit/documentation/palettekit/options),
[image placeholders](https://swiftpackageindex.com/2dubu/PaletteKit/documentation/palettekit/imagemeshplaceholders),
[palette graphics](https://swiftpackageindex.com/2dubu/PaletteKit/documentation/palettekit/card),
[how extraction works](https://swiftpackageindex.com/2dubu/PaletteKit/documentation/palettekit/algorithmdeepdive),
and [performance](https://swiftpackageindex.com/2dubu/PaletteKit/documentation/palettekit/performancetuning).

## Example

`Examples/PaletteKitDemo` is a SwiftUI app that picks a photo and shows its
palette, its swatches, an image mesh, and a lab for every graphic option.

```bash
make setup       # once: installs XcodeGen with Homebrew if it is missing
make demo-app    # generates PaletteKitDemo.xcodeproj and opens it in Xcode
```

## Contributing

Contributions are welcome. See [CONTRIBUTING.md](./CONTRIBUTING.md) for the
development workflow, testing expectations, and pull request guidelines.

## Acknowledgements

- [color-thief](https://github.com/lokesh/color-thief) by Lokesh Dhakar, where
  PaletteKit began, and whose OKLCH swatch scoring it follows.
- Android's Palette library, for the six swatch roles.
- Xiaolin Wu's color quantizer and Björn Ottosson's OKLab, which the
  extraction is built on.
- [ColorfulX](https://github.com/Lakr233/ColorfulX), for the motion of the
  animated gradient.
- BlurHash and ThumbHash, which set the bar for image placeholders.

## License

MIT. See [LICENSE](./LICENSE).
