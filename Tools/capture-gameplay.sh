#!/usr/bin/env bash
set -euo pipefail

app=${1:?Pass the Debug iOS Simulator .app path}
output=${2:?Pass the screenshot output directory}
# Reject a bad selector before looking up or provisioning a simulator.
base_stages=(walking parked driving boarding alighting damage boss collapse)
vehicle_stages=(gclass lada zhiguli monster-jeep)
stages=("${base_stages[@]}")
selector=${3:-}
case "$selector" in
    "") ;;
    all) stages+=("${vehicle_stages[@]}") ;;
    *)
        found=false
        for stage in "${base_stages[@]}" "${vehicle_stages[@]}"; do
            if [[ "$selector" == "$stage" ]]; then
                stages=("$stage")
                found=true
                break
            fi
        done
        if [[ "$found" != true ]]; then
            printf 'Unknown gameplay capture: %s\nUse all or one of: %s\n' \
                "$selector" "${base_stages[*]} ${vehicle_stages[*]}" >&2
            exit 2
        fi
        ;;
esac
# Keep the workflow's capture-source.json, but never mix old evidence with a
# new run. In particular, an early failure must not leave an old PNG beside
# a new failure receipt. Refuse rather than deleting a previous run.
for stage in "${base_stages[@]}" "${vehicle_stages[@]}"; do
    for suffix in .png .txt -launch.txt -system.log -metal-host.log; do
        artifact="$output/$stage$suffix"
        if [[ -e "$artifact" || -L "$artifact" ]]; then
            printf 'Previous capture output exists: %s\nUse a fresh screenshot output directory.\n' "$artifact" >&2
            exit 2
        fi
    done
done

# Catch device builds and incomplete .app bundles before booting a simulator.
bundle=$(python3 - "$app" <<'PY'
import os
import plistlib
import sys
from pathlib import Path

app = Path(sys.argv[1])
try:
    with (app / "Info.plist").open("rb") as source:
        info = plistlib.load(source)
except (OSError, ValueError, plistlib.InvalidFileException) as error:
    sys.exit(f"Cannot read simulator app Info.plist: {error}")

if not isinstance(info, dict):
    sys.exit("Expected a simulator app property list dictionary")
if info.get("CFBundleSupportedPlatforms") != ["iPhoneSimulator"]:
    sys.exit("Expected an iOS Simulator .app (not an iPhone device build)")
if info.get("DTPlatformName", "iphonesimulator") != "iphonesimulator":
    sys.exit("App build platform does not match iOS Simulator")
identifier = info.get("CFBundleIdentifier")
if not isinstance(identifier, str) or not identifier.strip():
    sys.exit("Simulator app is missing CFBundleIdentifier")
name = info.get("CFBundleExecutable")
if not isinstance(name, str) or not name or name in {".", ".."} or Path(name).name != name:
    sys.exit("Simulator app has an invalid CFBundleExecutable")
executable = app / name
if not executable.is_file() or not os.access(executable, os.X_OK):
    sys.exit(f"Simulator app executable is missing or not executable: {name}")
print(identifier)
PY
)
mkdir -p "$output"

scratch=$(mktemp -d)
device=""
console_pid=""
cleanup() {
    if [[ -n "$device" ]]; then
        xcrun simctl shutdown "$device" || true
        xcrun simctl delete "$device" || true
    fi
    if [[ -n "$console_pid" ]]; then
        kill "$console_pid" 2>/dev/null || true
        wait "$console_pid" 2>/dev/null || true
    fi
    rm -rf "$scratch"
}
trap cleanup EXIT

xcrun simctl list --json > "$scratch/simulators.json"
sdk_version=$(xcrun --sdk iphonesimulator --show-sdk-version)
selection=$(python3 - "$scratch/simulators.json" "$sdk_version" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as source:
    inventory = json.load(source)
runtimes = [runtime for runtime in inventory["runtimes"]
            if runtime["isAvailable"] and runtime["identifier"].startswith("com.apple.CoreSimulator.SimRuntime.iOS-")]

def version_components(version):
    return tuple(map(int, version.split(".")))

# Build and run on the same SDK line. Picking the newest runtime independently
# mixed the iOS 18.5 SDK with iOS 26.2 and its different SimMetalHost.
sdk_line = version_components(sys.argv[2])[:2]
compatible = [runtime for runtime in runtimes if version_components(runtime["version"])[:2] == sdk_line]
if not compatible:
    installed = ", ".join(runtime["version"] for runtime in runtimes) or "none"
    sys.exit(f"No iOS Simulator runtime for SDK {sys.argv[2]}; available iOS runtimes: {installed}")
runtime = max(compatible, key=lambda item: version_components(item["version"]))
iphone_types = [item["identifier"] for item in inventory["devicetypes"]
                if item["name"].startswith("iPhone")]
preferred = [f"com.apple.CoreSimulator.SimDeviceType.iPhone-{model}" for model in ("16-Pro", "17-Pro", "16", "17")]
device_type = next((item for item in preferred if item in iphone_types), None)
if device_type is None:
    sys.exit("No supported iPhone device type for gameplay capture")
print(device_type, runtime["identifier"])
PY
)
read -r device_type runtime <<< "$selection"
printf 'Simulator SDK=%s runtime=%s type=%s\n' "$sdk_version" "$runtime" "$device_type"
device=$(xcrun simctl create 'Mini Street City Capture' "$device_type" "$runtime")
xcrun simctl boot "$device"
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" "$app"
container=$(xcrun simctl get_app_container "$device" "$bundle" data)
receipt="$container/Documents/ministreet-capture-ready.txt"
failed=0

capture_diagnostics() {
    local stage=$1
    local report_dir
    local predicate='process == "MiniStreetCity" OR eventMessage CONTAINS[c] "com.ministreetcity.game" OR eventMessage CONTAINS[c] "Jetsam"'
    tail -n 40 "$output/$stage-launch.txt" >&2
    xcrun simctl spawn "$device" log show --last 3m --style compact --predicate "$predicate" \
        > "$output/$stage-system.log" 2>&1 || true
    tail -n 60 "$output/$stage-system.log" >&2
    if grep -q 'Connection to SimMetalHost.*was lost' "$output/$stage-system.log" && [[ -x /usr/bin/log ]]; then
        /usr/bin/log show --last 3m --style compact --predicate 'process == "SimMetalHost"' \
            > "$output/$stage-metal-host.log" 2>&1 || true
    fi
    for report_dir in "$HOME/Library/Logs/DiagnosticReports" \
        "$HOME/Library/Developer/CoreSimulator/Devices/$device/data/Library/Logs/CrashReporter"; do
        [[ -d "$report_dir" ]] || continue
        find "$report_dir" -type f -newer "$scratch/$stage.started" \
            \( -name 'MiniStreetCity*.ips' -o -name 'MiniStreetCity*.crash' -o -name 'JetsamEvent*.ips' \
               -o -name 'SimMetalHost*.ips' -o -name 'SimMetalHost*.crash' \) \
            -exec cp -n {} "$output/" \; 2>/dev/null || true
    done
}

# Read exactly one complete key=value field, regardless of its order.
receipt_value() {
    local receipt_line=$1 key=$2 token value="" matches=0
    local -a fields
    [[ "$receipt_line" == *[![:space:]]* && "$receipt_line" != *$'\n'* && "$receipt_line" != *$'\r'* ]] || return 1
    IFS=' ' read -r -a fields <<< "$receipt_line"
    for token in "${fields[@]}"; do
        [[ "$token" == "$key="* ]] || continue
        ((matches += 1))
        value=${token#*=}
    done
    [[ $matches == 1 && -n "$value" ]] || return 1
    printf '%s\n' "$value"
}

receipt_expect() {
    local receipt_line=$1 field actual
    shift
    for field in "$@"; do
        actual=$(receipt_value "$receipt_line" "${field%%=*}") || return 1
        [[ "$actual" == "${field#*=}" ]] || return 1
    done
}

receipt_at_least() {
    local actual
    actual=$(receipt_value "$1" "$2") || return 1
    [[ "$actual" =~ ^(0|[1-9][0-9]{0,8})$ ]] || return 1
    (( actual >= $3 ))
}

# Validate counts, not performance. Slow captures still produce usable evidence.
valid_callback_counts() {
    local receipt_line=$1 key token value matches
    local -a fields values
    values=()
    [[ "$receipt_line" == *[![:space:]]* && "$receipt_line" != *$'\n'* ]] || return 1
    IFS=' ' read -r -a fields <<< "$receipt_line"
    for key in callbackSamples startupSamples steadySamples callbackGapsOver50ms startupGapsOver50ms steadyGapsOver50ms; do
        matches=0
        value=""
        for token in "${fields[@]}"; do
            [[ "$token" == "$key="* ]] || continue
            ((matches += 1))
            value=${token#*=}
        done
        # Only canonical nonnegative integers, within safe arithmetic limits.
        [[ $matches == 1 && "$value" =~ ^(0|[1-9][0-9]{0,8})$ ]] || return 1
        values+=("$value")
    done
    local total=${values[0]} startup=${values[1]} steady=${values[2]}
    local gaps=${values[3]} startup_gaps=${values[4]} steady_gaps=${values[5]}
    (( startup > 0 && total == startup + steady &&
       gaps == startup_gaps + steady_gaps &&
       startup_gaps <= startup && steady_gaps <= steady ))
}

# simctl can report success before a usable render artifact is present.
# Require a complete PNG and verify the dimensions again after rotation.
png_geometry() {
    python3 - "$1" <<'PYPNG'
import struct
import sys
import zlib
from pathlib import Path

try:
    data = Path(sys.argv[1]).read_bytes()
    if not data.startswith(b"\x89PNG\r\n\x1a\n"):
        raise ValueError("not a PNG")
    cursor = 8
    size = None
    pixels = False
    complete = False
    while cursor + 12 <= len(data):
        length, kind = struct.unpack_from(">I4s", data, cursor)
        body = cursor + 8
        end = body + length
        if end + 4 > len(data):
            raise ValueError("truncated PNG chunk")
        crc, = struct.unpack_from(">I", data, end)
        if zlib.crc32(data[cursor + 4:end]) != crc:
            raise ValueError("damaged PNG chunk")
        if kind == b"IHDR":
            if cursor != 8 or length != 13:
                raise ValueError("invalid PNG header")
            width, height = struct.unpack_from(">II", data, body)
            if min(width, height) < 64:
                raise ValueError("screenshot dimensions are too small")
            size = width, height
        elif size is None:
            raise ValueError("missing PNG header")
        elif kind == b"IDAT":
            pixels = pixels or length > 0
        elif kind == b"IEND":
            complete = length == 0 and end + 4 == len(data)
            break
        cursor = end + 4
    if not (size and pixels and complete):
        raise ValueError("missing PNG image data or end marker")
    print(*size)
except (OSError, ValueError, struct.error) as error:
    sys.exit(f"Invalid simulator screenshot: {error}")
PYPNG
}

capture_png() {
    local screenshot=$1 dimensions width height rotated expected_width expected_height
    xcrun simctl io "$device" screenshot "$screenshot" || return 1
    dimensions=$(png_geometry "$screenshot") || return 1
    read -r width height <<< "$dimensions"
    if (( height > width )); then
        expected_width=$height
        expected_height=$width
        sips --rotate 270 "$screenshot" >/dev/null || return 1
        rotated=$(png_geometry "$screenshot") || return 1
        if [[ "$rotated" != "$expected_width $expected_height" ]]; then
            echo "Simulator screenshot rotation did not produce the expected dimensions" >&2
            return 1
        fi
    fi
}

for stage in "${stages[@]}"; do
    rm -f "$receipt"
    touch "$scratch/$stage.started"
    printf 'Launching capture %s\n' "$stage"
    SIMCTL_CHILD_MINISTREET_CAPTURE="$stage" \
        xcrun simctl launch --console "$device" "$bundle" > "$output/$stage-launch.txt" 2>&1 &
    console_pid=$!

    limit=60
    if [[ "$stage" == collapse ]]; then limit=120; fi
    for ((second = 0; second < limit; second++)); do
        if [[ -s "$receipt" ]]; then break; fi
        if ! kill -0 "$console_pid" 2>/dev/null; then
            launch_exit=0
            wait "$console_pid" || launch_exit=$?
            console_pid=""
            printf 'Simulator app exited during the %s capture (simctl status %s)\n' "$stage" "$launch_exit" | \
                tee "$output/$stage.txt" >&2
            capture_diagnostics "$stage"
            exit 1
        fi
        sleep 1
    done

    receipt_text=""
    if [[ -s "$receipt" ]]; then
        receipt_text=$(cat "$receipt")
    else
        receipt_text="failed $stage: no gameplay receipt"
        capture_diagnostics "$stage"
    fi
    printf '%s\n' "$receipt_text" | tee "$output/$stage.txt"
    # Retain screenshots and receipts even when a pose or resource check fails.
    if [[ "$receipt_text" != "ready $stage" && "$receipt_text" != "ready $stage "* ]]; then
        failed=1
    fi
    if ! receipt_expect "$receipt_text" car=mustang-gt-convertible wheels=4 anchors=3 rigs=3 hdr=true; then
        echo "RealityKit did not load all primary assets for the $stage frame" >&2
        failed=1
    fi
    if [[ -f "$app/character-preview-fit.json" ]] && ! receipt_expect "$receipt_text" candidateRigs=3; then
        echo "Not all three candidate character profiles loaded" >&2
        failed=1
    fi
    if ! receipt_expect "$receipt_text" cityLOD=true; then
        echo "City near/far detail groups did not pass capture verification" >&2
        failed=1
    fi
    if ! receipt_expect "$receipt_text" facadeTextures=5; then
        echo "Coastal facade palette lost its color or normal texture resources" >&2
        failed=1
    fi
    if ! receipt_expect "$receipt_text" clearSky=true; then
        echo "Clear sky presentation was not configured" >&2
        failed=1
    fi
    if ! receipt_expect "$receipt_text" coastalBuildings=21; then
        echo "Expected 21 imported coastal buildings with both detail levels" >&2
        failed=1
    fi
    if ! receipt_expect "$receipt_text" cityGreenery=true; then
        echo "City landscaping did not load" >&2
        failed=1
    fi
    if ! receipt_expect "$receipt_text" vehicleArt=true; then
        echo "Vehicle preview articulated entities missing" >&2
        failed=1
    fi
    if ! receipt_expect "$receipt_text" helicopterAsset=light-helicopter; then
        echo "The offline helicopter and its rotor pivots did not load" >&2
        failed=1
    fi
    if ! receipt_expect "$receipt_text" tankAsset=battle-tank tankTrackLinks=80; then
        echo "The bundled tank or its animated track assemblies did not load" >&2
        failed=1
    fi
    if ! receipt_expect "$receipt_text" gClassAsset=g-class gClassMaterials=true; then
        echo "G-Class import or its paint, glass and lamp damage bindings are missing" >&2
        failed=1
    fi
    if ! receipt_expect "$receipt_text" ladaAsset=lada ladaMaterials=true; then
        echo "Lada import or damage material bindings are missing" >&2
        failed=1
    fi
    if ! receipt_expect "$receipt_text" zhiguliAsset=zhiguli zhiguliMaterials=true; then
        echo "Zhiguli import or damage material bindings are missing" >&2
        failed=1
    fi
    if ! receipt_expect "$receipt_text" monsterJeepAsset=monster-jeep monsterJeepMaterials=true; then
        echo "Monster jeep import or damage material bindings are missing" >&2
        failed=1
    fi
    case "$stage" in
        gclass|lada|zhiguli|monster-jeep)
            if ! receipt_expect "$receipt_text" rollingWheels=4 damageCycle=true; then
                echo "$stage wheel motion or cosmetic damage/reset cycle failed" >&2
                failed=1
            fi
            ;;
    esac
    if ! receipt_expect "$receipt_text" streetWheels=true streetWheelCount=16; then
        echo "Street vehicle wheel groups missing" >&2
        failed=1
    fi
    if ! receipt_at_least "$receipt_text" pedestrians 12; then
        echo "Stateful pedestrian crowd missing" >&2
        failed=1
    fi
    if ! receipt_at_least "$receipt_text" redPaintParts 1; then
        echo "Mustang red body paint did not resolve to a verified single-material part" >&2
        failed=1
    fi
    if ! receipt_expect "$receipt_text" bossRig=true bossAsset=boss-reptile bossImport=ok ||
       ! receipt_at_least "$receipt_text" bossDorsalSlots 1; then
        echo "The bundled reptile, its articulation or dorsal material did not load" >&2
        failed=1
    fi
    if ! valid_callback_counts "$receipt_text"; then
        printf 'Invalid callback counts for %s: missing, duplicated or inconsistent sample/gap totals\n' "$stage" >&2
        failed=1
    fi
    if [[ "$stage" == collapse ]] && ! receipt_expect "$receipt_text" collisionRemoved=true rubbleVisible=true; then
        echo "Full destruction fixture did not finish" >&2
        failed=1
    fi
    if [[ "$stage" == damage ]] && ! receipt_expect "$receipt_text" cosmeticPreview=true; then
        echo "Damage preview could not resolve Mustang material groups" >&2
        failed=1
    fi
    if [[ "$stage" == driving ]] && ! receipt_expect "$receipt_text" seatedRigs=3; then
        echo "RealityKit did not place all three character rigs in the Mustang" >&2
        failed=1
    fi
    sleep 1
    if ! capture_png "$output/$stage.png"; then
        printf 'No verified gameplay image for %s\n' "$stage" >&2
        failed=1
    fi
    xcrun simctl terminate "$device" "$bundle"
    # The console stays attached until the deliberate termination above.
    wait "$console_pid" || true
    console_pid=""
done
exit "$failed"
