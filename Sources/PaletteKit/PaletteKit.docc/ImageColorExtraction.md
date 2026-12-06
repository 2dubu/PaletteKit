# Extracting Image Colors in Swift

Read colors from a `UIImage`, a `CGImage`, image data, or a file, and use them
in SwiftUI and UIKit.

## Overview

``PaletteExtractor`` takes an ``ImageSource``, which has three cases. With
UIKit, it also takes a `UIImage` directly:

| You have | Pass |
| --- | --- |
| Encoded bytes, such as a download or a `PhotosPickerItem` | ``ImageSource/data(_:)`` |
| A file on disk | ``ImageSource/url(_:)`` |
| An image that is already decoded | ``ImageSource/cgImage(_:)`` |
| A `UIImage` | The image itself, as in `palette(from: image)` |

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

Pass a `UIImage` directly:

```swift
import PaletteKit
import UIKit

func dominantColor(of image: UIImage) async throws -> PaletteColor {
    try await PaletteExtractor().dominantColor(from: image)
}
```

The image is read with its orientation applied. That matters for
``ThumbnailMesh``, which records where colors are: passing `image.cgImage` instead
drops the orientation, so a photo taken in portrait would give a mesh lying on
its side.

A tint color or a symbol configuration is not applied, because UIKit adds them
only when it draws the image. To read the colors a tinted image or an SF
Symbol shows, draw it with `UIGraphicsImageRenderer` and pass the result.

An image made from a `CIImage` is rendered first. When you still have the
encoded data or the file, prefer those: PaletteKit can decode them at a
reduced size, which it cannot do for a `UIImage`.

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
