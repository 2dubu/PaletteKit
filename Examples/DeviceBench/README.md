# On-device benchmark harness

This Release-only research example runs PaletteKit measurements on an iOS
simulator or a USB-connected iPhone from the command line: one script builds,
installs and launches the app, streams its output and saves the results. Nothing
is tapped on the device. The app uses only PaletteKit's public API and is
separate from the demo app.

## Run it

Requirements: Xcode with the iOS platform, XcodeGen and `python3`. A device also
must be paired, unlocked and in Developer Mode, and Xcode's accounts must hold an
Apple ID for the signing team. From any directory:

```sh
xcrun simctl list devices        # simulator UDIDs
xcrun devicectl list devices     # device UDIDs
Examples/DeviceBench/run.sh SIMULATOR_UDID
DEVELOPMENT_TEAM=TEAM_ID Examples/DeviceBench/run.sh DEVICE_UDID
# Only some experiments; `environment` always runs:
Examples/DeviceBench/run.sh UDID environment,extraction
# Bundle your own photos as test images:
FIXTURES_DIR=/path/to/photos Examples/DeviceBench/run.sh UDID
```

The script regenerates the project, builds Release for that destination, boots
the simulator if needed, installs, launches with `--run <list> --exit-when-done`
and waits for `DEVICEBENCH_DONE`. It writes the result lines to
`results/<timestamp>-<model>.jsonl`, prints a summary and keeps the build and
console logs under `build/logs/`. Both folders, the generated project and
`Fixtures/` are git-ignored.

The logs contain your home directory path, signing identity, and the name and
identifier of the device. Keep them out of commits and bug reports. The list of
every paired device, which includes serial numbers, is read from a temporary
file and deleted.

It exits 0 on success, 1 when the build fails or the app does not report
completion (an incomplete run is saved as `.partial.jsonl`), 2 on a usage error
such as a missing `DEVELOPMENT_TEAM`, and 4 when the run finished but a record
carries an `error`. The app is stopped after `DEVICEBENCH_TIMEOUT` seconds
(default 1800); `run.sh` without arguments lists the other variables. Print the
summary of an earlier run with `python3 results.py summary results/FILE.jsonl`.

A simulator uses `simctl install` and `simctl launch --console-pty`. A device
uses `devicectl device install app` and `devicectl device process launch
--console`; if the console yields no results, `Documents/results.json` is copied
back with `devicectl device copy from`. `DEVICEBENCH_TRANSPORT=devicectl` drives
a simulator through the same install and launch commands as a device.

## Test images

Every image file in `Fixtures/` is bundled as a base image. `FIXTURES_DIR` copies
images into that folder; it adds to what is already there, so empty the folder to
start over. Without any fixture the app renders a deterministic photo-like image:
gradients, soft color blobs, low-frequency variation and per-pixel grain. Do not
commit image files.

Each base image is rendered at about 1 MP and 12 MP (the largest size with its
aspect ratio that stays within 1,000,000 and 12,000,000 pixels) and encoded on
the device with ImageIO as JPEG and HEIC at quality 0.9. A fixture smaller than
12 MP is upscaled, which makes it smoother and cheaper to decode than a photo
taken at that size.

Files in `Fixtures/Originals/` are measured exactly as they are, by the
`originals` experiment. Put camera files there when decode cost matters: a
re-encoded image has neither the tile layout nor the embedded thumbnail, gain
map and color profile of a photo straight from the camera.

## Output

The app prints one `DEVICEBENCH_RESULT <json>` line per record and mirrors all
records to `Documents/results.json`. Every record has `experiment`, `sequence`,
`elapsed_seconds` and the `thermal_state` at that moment. Timings are
`{"median", "min", "max"}` in milliseconds over `runs` repetitions, after
`warmup_runs` untimed ones where stated. A failed case becomes a record with
`error` and `subject`, and the remaining cases still run. One record type comes
from shared setup: `fixtures`, for each generated test image with its encode
time.

## Experiments

- `environment`: hardware model, OS, core counts, memory, Low Power Mode,
  simulator flag, build configuration and PaletteKit version.
- `extraction`: `PaletteExtractor.palette(from:configuration:)` on each encoded
  image through `.data`. Configurations: the default (longest edge 256), a
  longest edge of 128, 512 and 1000, and no downsampling, the reference, which
  is skipped above 12 MP. Records hold the time around the call, the palette,
  its OKLab distance to the reference, and `task_vm_info.phys_footprint` before
  and after. Because an extraction frees its buffers before returning,
  `peak_during_bytes` comes from one more untimed run that is polled every
  millisecond.
- `thumbnailmesh`: `ThumbnailMesh(fitting:columns:rows:)` on each encoded image for a 4×4
  and a 4×3 grid, which includes decoding, and `makeCGImage(width:height:)` at
  64 pixels and at 360×240.
- `decode`: ImageIO on the same encoded images: thumbnails with a maximum pixel
  size of 128, 256 and 1000, each also with `kCGImageSourceSubsampleFactor` 2, 4
  and 8, a full decode, and a full decode with each factor. Every result is
  drawn into a bitmap context so that deferred decoding is included.
- `originals`: `PaletteExtractor.palette(from:)` with the default configuration on each
  file in `Fixtures/Originals/`, with the peak footprint.

To add one, create a file in `Sources/Experiments/` with a type conforming to
`Experiment` and append it to `ExperimentRegistry.all`.

## Interpretation

Simulator timings are not device timings. A simulator runs on the Mac's CPU and
GPU with the Mac's memory, its image codecs and no thermal limit; use it to check
that the harness works, not to draw conclusions about an iPhone.

On a device, keep the screen unlocked, the battery charged and Low Power Mode
off, and let the device cool between runs: a `thermal_state` other than
`nominal` marks records that may be throttled. Leave the app in the foreground;
a move to the background is recorded as an `error`, because the timings around
it include the time the app was suspended. The work runs off the main actor
at user-initiated priority. Run counts are small (3 to 20), so treat medians as
indicative and compare runs made under the same conditions.

The first run on a device registers it with the signing team, which needs the
team's Apple Account in Xcode's settings.
