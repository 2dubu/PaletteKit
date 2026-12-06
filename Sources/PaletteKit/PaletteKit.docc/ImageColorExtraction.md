# Extracting Image Colors in Swift

Read colors from a `UIImage`, a `CGImage`, image data, or a file, and use them
in SwiftUI and UIKit.

## Overview

``PaletteExtractor`` takes an ``ImageSource``, which has three cases:

| You have | Pass |
| --- | --- |
| Encoded bytes, such as a download or a `PhotosPickerItem` | ``ImageSource/data(_:)`` |
| A file on disk | ``ImageSource/url(_:)`` |
| An image that is already decoded | ``ImageSource/cgImage(_:)`` |

Prefer the encoded forms when you have a choice. PaletteKit decodes them at a
reduced size, which takes far less time and memory than decoding the whole
image, and it applies the EXIF orientation. A `CGImage` has already paid for
its decode.

## Extract from image data

```swift
import PaletteKit

func palette(for data: Data) async throws -> Palette {
    try await PaletteExtractor().palette(from: .data(data))
}
```

## Extract from a file

```swift
let palette = try await PaletteExtractor().palette(from: .url(fileURL))
```

PaletteKit does not download images. For a remote URL, fetch the bytes with
your networking code and pass them as data, which keeps caching,
authentication, and retries where you already handle them:

```swift
let (data, _) = try await URLSession.shared.data(from: remoteURL)
let palette = try await PaletteExtractor().palette(from: .data(data))
```

## Extract from a UIImage

A `UIImage` backed by a `CGImage` passes it directly:

```swift
import PaletteKit
import UIKit

func dominantColor(of image: UIImage) async throws -> PaletteColor? {
    guard let cgImage = image.cgImage else { return nil }
    return try await PaletteExtractor().dominantColor(from: .cgImage(cgImage))
}
```

`UIImage.cgImage` ignores the image's orientation, which does not change its
colors, so the palette is the same. It does matter for ``ImageMesh``, which
records where colors are; pass the original data or file there. An image
backed only by a `CIImage` has no `cgImage`; render one first or keep the
original data.

## Extract from a SwiftUI photo picker

```swift
import PaletteKit
import PhotosUI
import SwiftUI

struct PalettePicker: View {
    @State private var item: PhotosPickerItem?
    @State private var palette: Palette?

    var body: some View {
        PhotosPicker("Choose a Photo", selection: $item, matching: .images)
            .task(id: item) {
                guard let data = try? await item?.loadTransferable(type: Data.self) else { return }
                palette = try? await PaletteExtractor().palette(from: .data(data))
            }
    }
}
```

The `task(id:)` modifier cancels the previous extraction when the selection
changes, and the extractor stops early when its task is cancelled.

## Show the colors in SwiftUI

``PaletteColor`` conforms to `ShapeStyle`:

```swift
struct PaletteStrip: View {
    let palette: Palette

    var body: some View {
        HStack(spacing: 0) {
            ForEach(palette.colors, id: \.self) { color in
                Rectangle().fill(color)
            }
        }
    }
}
```

## Show the colors in UIKit

```swift
let swatches = try await PaletteExtractor().swatches(from: .data(imageData))

view.backgroundColor = UIColor(swatches.color(for: .vibrant, fallback: .black))
label.textColor = UIColor(swatches.textColor(for: .vibrant, fallback: .white))
layer.borderColor = swatches.color(for: .muted, fallback: .white).cgColor
```

The SwiftUI, UIKit, and Core Graphics colors are all sRGB. See
<doc:ColorSpaces> for how wide-gamut images are handled.

## Extract off the main actor

The extraction methods are `async` and run on the task that calls them, away
from the main actor. Call them from a `Task` or a `task` modifier and update
your interface with the result. Extracting from a 12-megapixel iPhone photo
takes 2 to 5 milliseconds on the phones measured in <doc:PerformanceTuning>.
