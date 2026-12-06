#!/bin/bash
# Builds DeviceBench in Release for one simulator or USB-connected device, runs it there with
# no interaction and collects its results. Run from any directory; see README.md.
set -euo pipefail

usage() {
    cat >&2 <<EOF
Usage: $0 <device-or-simulator-udid> [experiment-list]

  experiment-list   Comma-separated experiment names, for example "environment,extraction".
                    Omitted or "all" runs every experiment.

Environment:
  DEVELOPMENT_TEAM           Apple Developer team id. Required for a physical device.
  FIXTURES_DIR               Directory whose image files are copied into Fixtures/ and bundled.
  DEVICEBENCH_TIMEOUT        Seconds the app may run before it is stopped (default 1800).
  DEVICEBENCH_BUILD_TIMEOUT  Seconds xcodebuild may run (default 1800).
  DEVICEBENCH_TRANSPORT      "simctl" or "devicectl". Defaults to simctl for a simulator and
                             devicectl for a device; devicectl can also drive a simulator.
  DEVICEBENCH_RESULTS_FROM   "file" reads Documents/results.json instead of the console output.

Exit status: 0 success, 1 build or run failure, 2 usage error, 4 finished but a record reports an error.
EOF
    exit 2
}

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
    usage
fi
udid="$1"
experiments="${2:-all}"
if [ -z "$experiments" ]; then
    experiments="all"
fi

example_dir="$(cd "$(dirname "$0")" && pwd)"
helper="$example_dir/results.py"
bundle_id="com.paletteKit.devicebench"
run_timeout="${DEVICEBENCH_TIMEOUT:-1800}"
build_timeout="${DEVICEBENCH_BUILD_TIMEOUT:-1800}"
for value in "$run_timeout" "$build_timeout"; do
    case "$value" in
        ''|*[!0-9]*) echo "error: timeouts must be whole seconds, got '$value'." >&2; exit 2 ;;
    esac
done

timestamp="$(date +%Y%m%d-%H%M%S)"
# The app copies this token into its results, which tells this run apart from a leftover file.
run_id="$timestamp-$$"
build_dir="$example_dir/build"
log_dir="$build_dir/logs/$run_id"
results_dir="$example_dir/results"
fixtures_dir="$example_dir/Fixtures"
mkdir -p "$log_dir" "$results_dir" "$fixtures_dir"

fail() {
    echo "error: $*" >&2
    exit 1
}

child_pid=""
stop_child() {
    if [ -n "$child_pid" ] && kill -0 "$child_pid" 2>/dev/null; then
        kill "$child_pid" 2>/dev/null || true
    fi
}
trap stop_child EXIT
trap 'exit 130' INT TERM

# Runs a command and stops it after the given number of seconds. Returns 124 on a timeout.
run_with_timeout() {
    local seconds="$1"
    shift
    "$@" &
    child_pid=$!
    local started
    started="$(date +%s)"
    while kill -0 "$child_pid" 2>/dev/null; do
        if [ $(( $(date +%s) - started )) -ge "$seconds" ]; then
            stop_child
            wait "$child_pid" 2>/dev/null || true
            child_pid=""
            return 124
        fi
        sleep 1
    done
    local status=0
    wait "$child_pid" || status=$?
    child_pid=""
    return "$status"
}

# --- Destination -------------------------------------------------------------

# The device list names every paired device with its serial number. It is read
# from a temporary file that is removed at once, so it is never kept with the logs.
find_physical_device() {
    local list status=0
    list="$(mktemp "${TMPDIR:-/tmp}/devicebench-devices.XXXXXX")" || return 1
    # This runs in a command substitution, so an interrupt would otherwise
    # end it before the file is removed.
    trap 'rm -f "$list"; exit 130' INT TERM
    xcrun devicectl list devices --timeout 60 --json-output "$list" > /dev/null 2>&1 \
        && python3 "$helper" find-device "$list" "$udid" || status=$?
    rm -f "$list"
    return "$status"
}

xcode_udid="$udid"
if info="$(xcrun simctl list devices -j | python3 "$helper" find-simulator "$udid")"; then
    kind="simulator"
    IFS=$'\t' read -r device_name device_state <<< "$info"
elif info="$(find_physical_device)"; then
    kind="physical"
    # xcodebuild matches the hardware UDID, while devicectl also accepts other identifiers.
    IFS=$'\t' read -r xcode_udid device_name device_state <<< "$info"
else
    echo "error: $udid is neither an available simulator nor a physical device known to devicectl." >&2
    echo "       List candidates with 'xcrun simctl list devices' and 'xcrun devicectl list devices'." >&2
    exit 2
fi

if [ "$kind" = physical ]; then
    if [ -z "${DEVELOPMENT_TEAM:-}" ]; then
        echo "error: DEVELOPMENT_TEAM is not set. A physical device needs a signed build:" >&2
        echo "       DEVELOPMENT_TEAM=<team id> $0 $udid" >&2
        exit 2
    fi
    if [ "$device_state" = unavailable ]; then
        echo "error: $device_name is paired but not reachable. Connect it over USB and unlock it." >&2
        exit 2
    fi
fi

transport="${DEVICEBENCH_TRANSPORT:-}"
if [ -z "$transport" ]; then
    if [ "$kind" = simulator ]; then transport="simctl"; else transport="devicectl"; fi
fi
case "$transport" in
    simctl)
        if [ "$kind" != simulator ]; then
            echo "error: simctl cannot drive a physical device." >&2
            exit 2
        fi
        ;;
    devicectl) ;;
    *)
        echo "error: DEVICEBENCH_TRANSPORT must be 'simctl' or 'devicectl'." >&2
        exit 2
        ;;
esac
echo "Destination: $device_name ($kind, $udid) via $transport"

# --- Fixtures ----------------------------------------------------------------

if [ -n "${FIXTURES_DIR:-}" ]; then
    if [ ! -d "$FIXTURES_DIR" ]; then
        echo "error: FIXTURES_DIR is not a directory: $FIXTURES_DIR" >&2
        exit 2
    fi
    copied=0
    for file in "$FIXTURES_DIR"/*; do
        [ -f "$file" ] || continue
        extension="$(printf '%s' "${file##*.}" | tr '[:upper:]' '[:lower:]')"
        case "$extension" in
            png|jpg|jpeg|heic|heif|tif|tiff|webp|bmp|gif|avif|dng)
                cp "$file" "$fixtures_dir/"
                copied=$((copied + 1))
                ;;
        esac
    done
    echo "Copied $copied image(s) from $FIXTURES_DIR into Fixtures/."
fi
fixture_count="$(find "$fixtures_dir" -maxdepth 1 -type f ! -name '.*' | wc -l | tr -d ' ')"
if [ "$fixture_count" -gt 0 ]; then
    echo "Bundling $fixture_count file(s) from Fixtures/."
else
    echo "Fixtures/ is empty: the app uses its procedural image."
fi

# --- Build -------------------------------------------------------------------

echo "Generating the Xcode project..."
if ! xcodegen generate --spec "$example_dir/project.yml" > "$log_dir/xcodegen.log" 2>&1; then
    cat "$log_dir/xcodegen.log" >&2
    fail "xcodegen failed."
fi

build_arguments=(
    build
    -project "$example_dir/DeviceBench.xcodeproj"
    -scheme DeviceBench
    -configuration Release
    -destination "id=$xcode_udid"
    -derivedDataPath "$build_dir/DerivedData"
)
if [ "$kind" = simulator ]; then
    build_arguments+=(CODE_SIGNING_ALLOWED=NO)
    app="$build_dir/DerivedData/Build/Products/Release-iphonesimulator/DeviceBench.app"
else
    build_arguments+=(-allowProvisioningUpdates -allowProvisioningDeviceRegistration "DEVELOPMENT_TEAM=$DEVELOPMENT_TEAM")
    app="$build_dir/DerivedData/Build/Products/Release-iphoneos/DeviceBench.app"
fi

echo "Building DeviceBench (Release)..."
build_status=0
run_with_timeout "$build_timeout" xcodebuild "${build_arguments[@]}" > "$log_dir/build.log" 2>&1 || build_status=$?
if [ "$build_status" -ne 0 ]; then
    grep -E "error:|BUILD FAILED" "$log_dir/build.log" | sort -u | head -40 >&2 || true
    if [ "$build_status" -eq 124 ]; then
        fail "xcodebuild did not finish within $build_timeout s. Log: $log_dir/build.log"
    fi
    fail "xcodebuild failed with status $build_status. Log: $log_dir/build.log"
fi
[ -d "$app" ] || fail "The build did not produce $app."

# --- Install -----------------------------------------------------------------

if [ "$kind" = simulator ]; then
    echo "Booting the simulator if needed..."
    run_with_timeout 300 xcrun simctl bootstatus "$udid" -b > "$log_dir/boot.log" 2>&1 \
        || fail "The simulator did not boot. Log: $log_dir/boot.log"
fi

echo "Installing..."
if [ "$transport" = simctl ]; then
    install_command=(xcrun simctl install "$udid" "$app")
else
    install_command=(xcrun devicectl device install app --device "$udid" "$app")
fi
if ! run_with_timeout 300 "${install_command[@]}" > "$log_dir/install.log" 2>&1; then
    tail -n 20 "$log_dir/install.log" >&2
    fail "Installation failed. Log: $log_dir/install.log"
fi

# --- Launch ------------------------------------------------------------------

app_arguments=(--run "$experiments" --exit-when-done --run-id "$run_id")
if [ "$transport" = simctl ]; then
    launch_command=(xcrun simctl launch --console-pty --terminate-running-process "$udid" "$bundle_id")
else
    # The separator keeps devicectl from reading the app's arguments as its own options.
    launch_command=(
        xcrun devicectl device process launch --device "$udid" --console --terminate-existing -- "$bundle_id"
    )
fi

console_log="$log_dir/console.log"
: > "$console_log"
shown_lines=0
# Prints the progress and error lines that arrived since the last call.
show_progress() {
    local total
    total="$(wc -l < "$console_log" | tr -d ' ')"
    if [ "$total" -gt "$shown_lines" ]; then
        sed -n "$((shown_lines + 1)),${total}p" "$console_log" | tr -d '\r' \
            | sed -n -e 's/^DEVICEBENCH_PROGRESS /  /p' -e 's/^DEVICEBENCH_ERROR /  error: /p'
        shown_lines="$total"
    fi
}

echo "Running experiments: $experiments (timeout $run_timeout s)"
launch_started="$(date +%s)"
timed_out=0
"${launch_command[@]}" "${app_arguments[@]}" > "$console_log" 2>&1 < /dev/null &
child_pid=$!
while kill -0 "$child_pid" 2>/dev/null; do
    show_progress
    if [ $(( $(date +%s) - launch_started )) -ge "$run_timeout" ]; then
        timed_out=1
        # Both launchers forward the signal to the app.
        stop_child
        break
    fi
    sleep 1
done
wait "$child_pid" 2>/dev/null || true
child_pid=""
show_progress
if [ "$timed_out" -eq 1 ] && [ "$kind" = simulator ]; then
    xcrun simctl terminate "$udid" "$bundle_id" > /dev/null 2>&1 || true
fi

# --- Collect -----------------------------------------------------------------

collected="$log_dir/results.jsonl"
read -r record_count invalid_count done_flag <<< "$(python3 "$helper" from-console "$console_log" "$collected")"
record_count="${record_count:-0}"
invalid_count="${invalid_count:-0}"
done_flag="${done_flag:-0}"

# Copies Documents/results.json out of the app's data container.
fetch_results_file() {
    local destination="$1"
    rm -rf "$destination"
    if [ "$kind" = simulator ]; then
        local container
        container="$(xcrun simctl get_app_container "$udid" "$bundle_id" data 2>/dev/null)" || return 1
        cp "$container/Documents/results.json" "$destination" 2>/dev/null || return 1
    else
        xcrun devicectl device copy from --device "$udid" --domain-type appDataContainer \
            --domain-identifier "$bundle_id" --source Documents/results.json --destination "$destination" \
            >> "$log_dir/copy.log" 2>&1 || return 1
        # devicectl may treat the destination as a directory and place the file inside it.
        if [ -d "$destination" ] && [ -f "$destination/results.json" ]; then
            mv "$destination/results.json" "$destination.tmp" && rm -rf "$destination" \
                && mv "$destination.tmp" "$destination"
        fi
        [ -f "$destination" ] || return 1
    fi
}

# Prints "running", "stopped" or "unknown" for the app on a physical device.
app_state() {
    local processes
    if [ "$kind" != physical ] \
        || ! processes="$(xcrun devicectl device info processes --device "$udid" --timeout 30 2>/dev/null)"; then
        echo "unknown"
    elif printf '%s\n' "$processes" | grep -q "/DeviceBench.app/DeviceBench"; then
        echo "running"
    elif printf '%s\n' "$processes" | grep -q "/"; then
        echo "stopped"
    else
        echo "unknown"
    fi
}

if [ "${DEVICEBENCH_RESULTS_FROM:-console}" = file ] || [ "$record_count" -eq 0 ] || [ "$invalid_count" -gt 0 ]; then
    echo "Reading Documents/results.json from the app container..."
    console_count="$record_count"
    record_count=0
    done_flag=0
    last_change="$(date +%s)"
    last_count=-1
    final_pass=0
    while :; do
        if fetch_results_file "$log_dir/results.json" \
            && file_status="$(python3 "$helper" from-file "$log_dir/results.json" "$collected" "$run_id")"; then
            read -r record_count done_flag <<< "$file_status"
        fi
        if [ "$done_flag" -eq 1 ] || [ "$final_pass" -eq 1 ] || [ "$timed_out" -eq 1 ]; then
            break
        fi
        now="$(date +%s)"
        if [ "$record_count" -ne "$last_count" ]; then
            last_count="$record_count"
            last_change="$now"
        fi
        if [ $(( now - launch_started )) -ge "$run_timeout" ]; then
            timed_out=1
            break
        fi
        # The launcher may have returned while the app is still running, so the file is read
        # again until the app has stopped, or until it has not grown for two minutes.
        case "$(app_state)" in
            running) ;;
            stopped) final_pass=1; continue ;;
            *) if [ "$kind" != physical ] || [ $(( now - last_change )) -ge 120 ]; then break; fi ;;
        esac
        sleep 5
    done
    if [ "$record_count" -eq 0 ]; then
        # The file could not be read, so the valid console records are kept as a partial result.
        record_count="$console_count"
    fi
fi

model="$(python3 "$helper" model "$collected")"
results_file="$results_dir/$timestamp-$model.jsonl"

if [ "$done_flag" -ne 1 ]; then
    if [ "$timed_out" -eq 1 ]; then
        echo "error: the app did not finish within $run_timeout s." >&2
    else
        echo "error: DEVICEBENCH_DONE never appeared: the app stopped before finishing." >&2
    fi
    echo "Last console lines ($console_log):" >&2
    tr -d '\r' < "$console_log" | grep -v '^DEVICEBENCH_RESULT ' | tail -n 15 | cut -c 1-300 >&2 || true
    if [ "$record_count" -gt 0 ]; then
        # The different extension keeps an incomplete run from being read as a finished one.
        partial_file="$results_dir/$timestamp-$model.partial.jsonl"
        cp "$collected" "$partial_file"
        echo "Partial results ($record_count records): $partial_file" >&2
    fi
    exit 1
fi
cp "$collected" "$results_file"

echo
summary_status=0
python3 "$helper" summary "$results_file" || summary_status=$?
echo
echo "Results: $results_file ($record_count records)"
echo "Logs:    $log_dir"
exit "$summary_status"
