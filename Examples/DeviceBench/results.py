#!/usr/bin/env python3
"""Helpers for run.sh: destination lookup, result collection and the summary.

The summary also works on its own:

    python3 results.py summary results/<timestamp>-<model>.jsonl
"""
import json
import re
import sys
from collections import Counter, defaultdict

RESULT_PREFIX = "DEVICEBENCH_RESULT "
DONE_MARKER = "DEVICEBENCH_DONE"


def find_simulator(udid):
    """Reads `xcrun simctl list devices -j` on stdin and prints `name<TAB>state` for `udid`."""
    for devices in json.load(sys.stdin).get("devices", {}).values():
        for device in devices:
            if device.get("udid", "").upper() == udid.upper() and device.get("isAvailable", True):
                print(f"{device.get('name', 'simulator')}\t{device.get('state', 'unknown')}")
                return 0
    return 1


def find_device(path, udid):
    """Reads `xcrun devicectl list devices --json-output` and prints `udid<TAB>name<TAB>state`.

    Xcode 27 lists simulators here as well, so only entries that are not simulated count.
    Older versions use the `hardwareProperties` family of keys instead of `properties`.
    """
    with open(path) as file:
        devices = json.load(file).get("result", {}).get("devices", [])
    wanted = udid.upper()
    for device in devices:
        properties = device.get("properties", {})
        hardware = properties.get("hardware") or device.get("hardwareProperties", {})
        if hardware.get("reality", "physical") != "physical":
            continue
        identifiers = {
            str(value).upper()
            for value in (
                hardware.get("udid"),
                device.get("identifier"),
                hardware.get("serialNumber"),
                hardware.get("ecid"),
            )
            if value
        }
        if wanted not in identifiers:
            continue
        connection = properties.get("connection") or device.get("connectionProperties", {})
        state = connection.get("state") or connection.get("tunnelState") or "unknown"
        name = (properties.get("state") or device.get("deviceProperties", {})).get("name", "device")
        print(f"{hardware.get('udid', udid)}\t{name}\t{state}")
        return 0
    return 1


def from_console(console_path, output_path):
    """Extracts the result lines of a console log and prints `<records> <invalid> <done>`.

    A line that is not valid JSON means other output was interleaved with it, so the caller
    should prefer the results file that the app wrote.
    """
    records, invalid, done = [], 0, 0
    with open(console_path, errors="replace") as file:
        for raw in file:
            line = raw.rstrip("\r\n")
            if line == DONE_MARKER:
                done = 1
            elif line.startswith(RESULT_PREFIX):
                payload = line[len(RESULT_PREFIX):]
                try:
                    json.loads(payload)
                except ValueError:
                    invalid += 1
                else:
                    records.append(payload)
    with open(output_path, "w") as file:
        file.writelines(record + "\n" for record in records)
    print(len(records), invalid, done)
    return 0


def from_file(results_path, output_path, run_id):
    """Converts the app's `results.json` to JSON lines and prints `<records> <done>`.

    Fails when the file belongs to another run, which is how a leftover file looks.
    """
    try:
        with open(results_path) as file:
            document = json.load(file)
    except (OSError, ValueError):
        return 1
    if document.get("run_id") != run_id:
        return 1
    results = document.get("results", [])
    with open(output_path, "w") as file:
        file.writelines(json.dumps(record, sort_keys=True, separators=(",", ":")) + "\n" for record in results)
    print(len(results), 1 if document.get("done") else 0)
    return 0


def load(path):
    with open(path) as file:
        return [json.loads(line) for line in file if line.strip()]


def model(path):
    """Prints a file-name-safe model such as `iPhone18_1`, with `-sim` appended for a simulator."""
    name = "unknown"
    try:
        for record in load(path):
            if record.get("experiment") == "environment":
                name = re.sub(r"[^A-Za-z0-9._-]", "_", record.get("model") or "unknown")
                if record.get("is_simulator"):
                    name += "-sim"
                break
    except (OSError, ValueError):
        pass
    print(name)
    return 0


def median_of(record, key):
    value = record.get(key)
    return value.get("median") if isinstance(value, dict) else None


def mean(values):
    values = [value for value in values if value is not None]
    return sum(values) / len(values) if values else None


def cell(value, digits=1):
    return "-" if value is None else f"{value:.{digits}f}"


def table(headers, rows):
    widths = [max(len(str(row[index])) for row in [headers] + rows) for index in range(len(headers))]
    for row in [headers] + rows:
        first = str(row[0]).ljust(widths[0])
        rest = "  ".join(str(value).rjust(width) for value, width in zip(row[1:], widths[1:]))
        print(f"  {first}  {rest}".rstrip())


def image_columns(records):
    """Returns the (encoding, size) pairs in the order they first appear."""
    columns = []
    for record in records:
        column = (record.get("encoding"), record.get("size"))
        if column not in columns:
            columns.append(column)
    return columns


def summarize_environment(records):
    environment = next((record for record in records if record.get("experiment") == "environment"), None)
    if environment is None:
        print("  No environment record.")
        return
    kind = "simulator" if environment.get("is_simulator") else "device"
    memory = environment.get("physical_memory_bytes", 0) / 1e9
    print(
        f"  {environment.get('model')} ({kind}), iOS {environment.get('os_version')}, "
        f"{environment.get('processor_count')} cores, {memory:.1f} GB RAM"
    )
    print(
        f"  {environment.get('build_configuration')} build, PaletteKit {environment.get('palettekit_version')}, "
        f"low power mode {'on' if environment.get('low_power_mode') else 'off'}, "
        f"thermal state {environment.get('thermal_state')} at start"
    )
    print(f"  Base images: {environment.get('fixture_count')} ({environment.get('fixture_source')})")
    if environment.get("is_simulator"):
        print("  Simulator run: these timings describe the host Mac, not an iPhone.")
    if environment.get("build_configuration") != "Release":
        print("  Not a Release build: do not use these timings.")


def summarize_extraction(records):
    records = [record for record in records if "wall_ms" in record and "config" in record]
    if not records:
        return
    columns = image_columns(records)
    configs = []
    for record in records:
        if record["config"] not in configs:
            configs.append(record["config"])
    images = len({record["image"] for record in records})
    print(f"\nExtraction: median ms and peak footprint in MB, mean over {images} image(s)")
    rows = []
    for config in configs:
        row = [config]
        for column in columns:
            matching = [
                record
                for record in records
                if record["config"] == config and (record["encoding"], record["size"]) == column
            ]
            wall = mean(median_of(record, "wall_ms") for record in matching)
            peak = mean(record.get("memory", {}).get("peak_during_bytes") for record in matching)
            peak = None if peak is None else peak / 1e6
            row.append("-" if wall is None else f"{cell(wall)} {cell(peak, 0)}MB")
        rows.append(row)
    table(["config"] + [f"{encoding} {size}" for encoding, size in columns], rows)

    distances = defaultdict(list)
    for record in records:
        distance = record.get("reference_distance")
        if distance:
            distances[record["config"]].append(distance["palette"])
    if distances:
        print("  Palette distance to the full-resolution result (OKLab, mean): " + ", ".join(
            f"{config} {mean(values):.4f}" for config, values in distances.items()
        ))


def summarize_thumbnailmesh(records):
    records = [record for record in records if "fit_ms" in record]
    if not records:
        return
    columns = image_columns(records)
    grids = []
    for record in records:
        if record["grid"] not in grids:
            grids.append(record["grid"])
    images = len({record["image"] for record in records})
    print(f"\nThumbnailMesh: median fit ms including decoding, mean over {images} image(s)")
    rows = []
    for grid in grids:
        row = [f"{grid} ({mean(record['data_bytes'] for record in records if record['grid'] == grid):.0f} B)"]
        for column in columns:
            matching = [
                record
                for record in records
                if record["grid"] == grid and (record["encoding"], record["size"]) == column
            ]
            row.append(cell(mean(median_of(record, "fit_ms") for record in matching)))
        rows.append(row)
    table(["grid"] + [f"{encoding} {size}" for encoding, size in columns], rows)

    sizes = []
    for record in records:
        for size in record.get("render_ms", {}):
            if size not in sizes:
                sizes.append(size)
    print("  Bitmap render, median ms: " + ", ".join(
        f"{size} px {mean(median_of(record['render_ms'], size) for record in records):.2f}" for size in sizes
    ))


def summarize_decode(records):
    records = [record for record in records if "strategy" in record and "total_ms" in record]
    if not records:
        return
    columns = image_columns(records)
    strategies = []
    for record in records:
        if record["strategy"] not in strategies:
            strategies.append(record["strategy"])
    images = len({record["image"] for record in records})
    print(f"\nDecode: median total ms, mean over {images} image(s)")
    rows = []
    for strategy in strategies:
        row = [strategy]
        for column in columns:
            matching = [
                record
                for record in records
                if record["strategy"] == strategy and (record["encoding"], record["size"]) == column
            ]
            row.append(cell(mean(median_of(record, "total_ms") for record in matching)))
        rows.append(row)
    table(["strategy"] + [f"{encoding} {size}" for encoding, size in columns], rows)


def summarize_originals(records):
    records = [record for record in records if "wall_ms" in record and "file" in record]
    if not records:
        return
    print("\nOriginals: default extraction on unmodified camera files, median ms")
    rows = []
    for record in records:
        megapixels = record["width"] * record["height"] / 1e6
        peak = record.get("peak_during_bytes")
        rows.append([
            record["file"],
            f"{megapixels:.1f} MP",
            f"{record['encoded_bytes'] / 1e6:.1f} MB",
            cell(median_of(record, "wall_ms")),
            "-" if peak is None else f"{peak / 1e6:.0f}MB",
        ])
    table(["file", "pixels", "size", "ms", "peak"], rows)
    print(f"  mean {cell(mean(median_of(record, 'wall_ms') for record in records))} ms over {len(records)} file(s)")


def summary(path):
    """Prints a short report. Returns 4 when any record reports an error, otherwise 0."""
    records = load(path)
    by_experiment = defaultdict(list)
    for record in records:
        by_experiment[record.get("experiment", "?")].append(record)

    print("Environment")
    summarize_environment(records)
    counts = Counter(record.get("experiment", "?") for record in records)
    print("  Records: " + ", ".join(f"{name} {count}" for name, count in counts.items()))

    worst = [record for record in records if record.get("thermal_state") not in (None, "nominal")]
    if worst:
        states = sorted({record["thermal_state"] for record in worst})
        print(
            f"  Thermal state left nominal from record {worst[0].get('sequence')} "
            f"({', '.join(states)}): later timings may be throttled."
        )

    summarize_extraction(by_experiment.get("extraction", []))
    # Runs recorded before the rename name the experiment "imagemesh".
    summarize_thumbnailmesh(by_experiment.get("thumbnailmesh", []) + by_experiment.get("imagemesh", []))
    summarize_decode(by_experiment.get("decode", []))
    summarize_originals(by_experiment.get("originals", []))

    failures = [record for record in records if "error" in record]
    if failures:
        print(f"\n{len(failures)} record(s) report an error:")
        for record in failures[:20]:
            subject = ", ".join(f"{key}={value}" for key, value in sorted(record.get("subject", {}).items()))
            print(f"  {record.get('experiment')}{' [' + subject + ']' if subject else ''}: {record['error']}")
        return 4
    return 0


COMMANDS = {
    "find-simulator": (find_simulator, 1),
    "find-device": (find_device, 2),
    "from-console": (from_console, 2),
    "from-file": (from_file, 3),
    "model": (model, 1),
    "summary": (summary, 1),
}


def main(arguments):
    if not arguments or arguments[0] not in COMMANDS or len(arguments) - 1 != COMMANDS[arguments[0]][1]:
        print(__doc__.strip(), file=sys.stderr)
        print("\nCommands: " + ", ".join(COMMANDS), file=sys.stderr)
        return 2
    function, _ = COMMANDS[arguments[0]]
    return function(*arguments[1:])


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
