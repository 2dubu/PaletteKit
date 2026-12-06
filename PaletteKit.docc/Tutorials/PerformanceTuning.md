# Performance Tuning

PaletteKit is built around the fact that the hot path lives in two
places: decoding pixels and building the MMCQ histogram.

## Decoding

For `Data` and URL sources, the loader first requests an ImageIO thumbnail with
`CGImageSourceCreateThumbnailAtIndex` and
`kCGImageSourceThumbnailMaxPixelSize`. This avoids a full-resolution decode
when thumbnail creation succeeds. ImageIO can fall back to a full decode, and
a `CGImage` source is already decoded before PaletteKit receives it. Adjust the
target with `downsample`:

```swift
ExtractionOptions(downsample: .maxEdge(1024))
```

## Histogram

MMCQ reads pixels once to fill a 32,768-bin 5-bit-per-channel histogram,
then runs median-cut on that histogram. Both steps run on the CPU.

An earlier Metal histogram backend was removed. Measured on an iPhone 18 Pro,
it was about three times slower than the CPU for the roughly 100,000 pixels
the default options sample, broke even near two million sampled pixels, and
paid about 114 ms of shader setup on first use. On an iPhone 12 mini it was
slower than the CPU at every size up to 12 million pixels.

## Instruments

PaletteKit emits `os_signpost` events on
`com.paletteKit / pointsOfInterest`. Record an Instruments trace with the
"Points of Interest" template to see the overall `extract` interval around a
call. Use `collectTimings` for separate decode, sample, and quantize durations.

## Measuring your own workloads

Swap in ``ExtractionOptions/collectTimings`` to get per-stage Duration
values on the returned ``Palette`` without reaching for Instruments.

```swift
let palette = try await extractor.palette(
    from: .url(url),
    options: ExtractionOptions(collectTimings: true)
)
print("decode:", palette.timings?.decode ?? .zero)
print("quantize:", palette.timings?.quantize ?? .zero)
print("engine:", palette.timings?.quantizerUsed ?? "unknown")
```
