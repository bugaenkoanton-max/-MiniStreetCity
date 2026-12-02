#!/usr/bin/env bash
set -euo pipefail

app=${1:?Pass the Debug iOS Simulator .app path}
output=${2:?Pass the screenshot output directory}
bundle=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")
mkdir -p "$output"

scratch=$(mktemp -d)
device=""
cleanup() {
    if [[ -n "$device" ]]; then
        xcrun simctl shutdown "$device" || true
        xcrun simctl delete "$device" || true
    fi
    rm -rf "$scratch"
}
trap cleanup EXIT

xcrun simctl list --json > "$scratch/simulators.json"
selection=$(python3 - "$scratch/simulators.json" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as source:
    inventory = json.load(source)
runtimes = [runtime for runtime in inventory["runtimes"]
            if runtime["isAvailable"] and runtime["identifier"].startswith("com.apple.CoreSimulator.SimRuntime.iOS-")]
if not runtimes:
    sys.exit("No available iOS simulator runtime")
runtime = max(runtimes, key=lambda item: tuple(map(int, item["version"].split("."))))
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
device=$(xcrun simctl create 'Mini Street City Capture' "$device_type" "$runtime")
xcrun simctl boot "$device"
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" "$app"
container=$(xcrun simctl get_app_container "$device" "$bundle" data)
receipt="$container/Documents/ministreet-capture-ready.txt"
failed=0

stages=(walking parked driving boarding alighting damage boss collapse)
case "${3:-}" in
    "") ;;
    gclass|lada|zhiguli|monster-jeep) stages=("$3") ;;
    *) echo "Unknown vehicle capture: $3" >&2; exit 2 ;;
esac
for stage in "${stages[@]}"; do
    rm -f "$receipt"
    launch=$(SIMCTL_CHILD_MINISTREET_CAPTURE="$stage" xcrun simctl launch "$device" "$bundle")
    pid=${launch##*: }
    [[ "$pid" =~ ^[0-9]+$ ]]

    limit=60
    if [[ "$stage" == collapse ]]; then limit=120; fi
    for ((second = 0; second < limit; second++)); do
        if [[ -s "$receipt" ]]; then break; fi
        if ! kill -0 "$pid" 2>/dev/null; then
            echo "Simulator app exited during the $stage capture" >&2
            exit 1
        fi
        sleep 1
    done

    receipt_text=""
    if [[ -s "$receipt" ]]; then
        receipt_text=$(cat "$receipt")
    else
        receipt_text="failed $stage: no gameplay receipt"
    fi
    printf '%s\n' "$receipt_text" | tee "$output/$stage.txt"
    # Retain screenshots and receipts even when a pose or resource check fails.
    if [[ "$receipt_text" != "ready $stage" && "$receipt_text" != "ready $stage "* ]]; then
        failed=1
    fi
    if [[ "$receipt_text" != *"car=mustang-gt-convertible wheels=4 anchors=3 rigs=3 hdr=true"* ]]; then
        echo "RealityKit did not load all primary assets for the $stage frame" >&2
        failed=1
    fi
    if [[ -f "$app/character-preview-fit.json" && "$receipt_text" != *"candidateRigs=3"* ]]; then
        echo "Not all three candidate character profiles loaded" >&2
        failed=1
    fi
    if [[ "$receipt_text" != *"cityLOD=true"* ]]; then
        echo "City near/far detail groups did not pass capture verification" >&2
        failed=1
    fi
    if [[ "$receipt_text" != *"facadeTextures=5"* ]]; then
        echo "Coastal facade palette lost its color or normal texture resources" >&2
        failed=1
    fi
    if [[ "$receipt_text" != *"clearSky=true"* ]]; then
        echo "Clear sky presentation was not configured" >&2
        failed=1
    fi
    if [[ "$receipt_text" != *"cityGreenery=true"* ]]; then
        echo "City landscaping did not load" >&2
        failed=1
    fi
    if [[ "$receipt_text" != *"vehicleArt=true"* ]]; then
        echo "Vehicle preview articulated entities missing" >&2
        failed=1
    fi
    if [[ "$receipt_text" != *"helicopterAsset=light-helicopter "* ]]; then
        echo "The offline helicopter and its rotor pivots did not load" >&2
        failed=1
    fi
    if [[ "$receipt_text" != *"tankAsset=battle-tank tankTrackLinks=80 "* ]]; then
        echo "The bundled tank or its animated track assemblies did not load" >&2
        failed=1
    fi
    if [[ "$receipt_text" != *"gClassAsset=g-class gClassMaterials=true "* ]]; then
        echo "G-Class import or its paint, glass and lamp damage bindings are missing" >&2
        failed=1
    fi
    if [[ "$receipt_text" != *"ladaAsset=lada ladaMaterials=true "* ]]; then
        echo "Lada import or damage material bindings are missing" >&2
        failed=1
    fi
    if [[ "$receipt_text" != *"zhiguliAsset=zhiguli zhiguliMaterials=true "* ]]; then
        echo "Zhiguli import or damage material bindings are missing" >&2
        failed=1
    fi
    if [[ ( "$stage" == lada || "$stage" == zhiguli ) && "$receipt_text" != "ready $stage rollingWheels=4 damageCycle=true "* ]]; then
        echo "$stage wheel motion or cosmetic damage/reset cycle failed" >&2
        failed=1
    fi
    if [[ "$receipt_text" != *"monsterJeepAsset=monster-jeep monsterJeepMaterials=true "* ]]; then
        echo "Monster jeep import or damage material bindings are missing" >&2
        failed=1
    fi
    if [[ "$stage" == monster-jeep && "$receipt_text" != "ready monster-jeep wheelPivots=4 damageCycle=true "* ]]; then
        echo "Monster jeep wheel pivots or cosmetic damage/reset cycle failed" >&2
        failed=1
    fi
    if [[ "$receipt_text" != *"streetWheels=true streetWheelCount=16"* ]]; then
        echo "Street vehicle wheel groups missing" >&2
        failed=1
    fi
    if [[ ! "$receipt_text" =~ pedestrians=([0-9]+) ]] || (( BASH_REMATCH[1] < 12 )); then
        echo "Stateful pedestrian crowd missing" >&2
        failed=1
    fi
    if [[ ! "$receipt_text" =~ redPaintParts=([0-9]+) ]] || (( BASH_REMATCH[1] < 1 )); then
        echo "Mustang red body paint did not resolve to a verified single-material part" >&2
        failed=1
    fi
    if [[ "$receipt_text" != *"bossRig=true bossAsset=boss-reptile bossImport=ok"* ]] ||
       [[ ! "$receipt_text" =~ bossDorsalSlots=[1-9][0-9]*[[:space:]] ]]; then
        echo "The bundled reptile, its articulation or dorsal material did not load" >&2
        failed=1
    fi
    if [[ ! "$receipt_text" =~ callbackSamples=([0-9]+) ]] || (( BASH_REMATCH[1] < 1 )); then
        echo "Frame callback metrics missing" >&2
        failed=1
    fi
    if [[ "$receipt_text" != *"startupSamples="* || "$receipt_text" != *"steadySamples="* ]]; then
        echo "Separate startup and steady-state timing missing" >&2
        failed=1
    fi
    if [[ "$stage" == collapse && "$receipt_text" != *"collisionRemoved=true rubbleVisible=true"* ]]; then
        echo "Full destruction fixture did not finish" >&2
        failed=1
    fi
    if [[ "$stage" == damage && "$receipt_text" != *"cosmeticPreview=true"* ]]; then
        echo "Damage preview could not resolve Mustang material groups" >&2
        failed=1
    fi
    if [[ "$stage" == driving && "$receipt_text" != *"seatedRigs=3"* ]]; then
        echo "RealityKit did not place all three character rigs in the Mustang" >&2
        failed=1
    fi
    sleep 1
    xcrun simctl io "$device" screenshot "$output/$stage.png"
    screenshot="$output/$stage.png"
    test -s "$screenshot"
    width=$(sips -g pixelWidth "$screenshot" | awk '/pixelWidth:/ {print $2}')
    height=$(sips -g pixelHeight "$screenshot" | awk '/pixelHeight:/ {print $2}')
    if ((height > width)); then
        sips --rotate 270 "$screenshot" >/dev/null
    fi
    xcrun simctl terminate "$device" "$bundle"
done
exit "$failed"
