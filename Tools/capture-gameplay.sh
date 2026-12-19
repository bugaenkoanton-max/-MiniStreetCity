#!/usr/bin/env bash
set -euo pipefail

control_only=${MSC_SIM_CONTROL_ONLY:-0}
# Only trusted checkpoint emitters use fd 3. Keep tool output out of the walking smoke.
exec 3>&1
walking_smoke=0
if [[ "${3:-}" == walking && "$control_only" != 1 ]]; then
    walking_smoke=1
    exec >/dev/null 2>&1
fi
app=${1:-}
disposable=${MSC_SIM_DISPOSABLE:-0}
if [[ "$disposable" == 1 ]]; then
    [[ "$app" == --build && -z "${MSC_SIM_DEVICE_STATE:-}" ]] || exit 2
fi
[[ "$control_only" == 1 || -n "$app" ]] || exit 2
output=${2:?Pass the screenshot output directory}
mkdir -p "$output"

scratch=$(mktemp -d)
device=""
device_type=""
# CoreSimulator can stop responding at teardown or while collecting diagnostics.
# Bound individual tool calls so a runner can retain the failing checkpoint.
runner="$(dirname "$0")/simulator-command.py"
run_bounded() {
    python3 "$runner" "$@"
}

cleanup() {
    if [[ -n "$device" && "$device_type" != existing-booted && -z "${MSC_SIM_DEVICE_STATE:-}" ]]; then
        run_bounded 20 xcrun simctl shutdown "$device" || true
        if [[ "$device_type" != existing-* ]]; then
            run_bounded 20 xcrun simctl delete "$device" || true
        fi
    fi
    rm -rf "$scratch"
}
trap cleanup EXIT

printf 'Simulator checkpoint: inventory\n' >&3
inventory_failure() {
    if [[ "$app" == --build && "$1" == 3 ]]; then exit 1; fi  # Already classified by discovery.
    if [[ "$1" == 124 ]]; then printf 'Simulator control: inventory-timeout\n' >&3
    else printf 'Simulator control: inventory-rejected\n' >&3; fi
    exit 1
}
if [[ "$app" == --build ]]; then
    sdk_version=${MSC_SIM_BUILD_SDK:-}
    [[ "$walking_smoke" == 1 && "${MSC_SIM_CONTROL:-0}" == 1 && -n "$sdk_version" ]] || inventory_failure 1
else
    run_bounded 20 xcrun simctl list --json > "$scratch/simulators.json" || inventory_failure "$?"
    sdk_version=$(run_bounded 20 xcrun --sdk iphonesimulator --show-sdk-version) || inventory_failure "$?"
fi
selection=$(python3 - "$scratch/simulators.json" "$sdk_version" "${MSC_SIM_USE_EXISTING:-0}" "$runner" "$app" <<'PY'
import json
import os
import re
import subprocess
import sys
import time

targeted = sys.argv[5] == "--build"
deadline = time.monotonic() + 40  # Share the old two 20 s budgets, including recovery.
retried = False

def mark(label):
    os.write(3, f"Simulator inventory: {label}\n".encode())

def fail(label):
    mark(label)
    sys.exit(3)

def query(stage, *args):
    global retried
    while True:
        left = deadline - time.monotonic()
        if left <= 0:
            fail(stage + "-timeout")
        result = subprocess.run([sys.executable, sys.argv[4], str(min(20, left)), "xcrun", *args],
                                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        if time.monotonic() >= deadline:
            fail(stage + "-timeout")
        if result.returncode == 0:
            return result.stdout
        if result.returncode != 124:
            fail(stage + "-rejected")
        # One fresh read-only client after a cold-start timeout. Never retry boot or launch.
        if retried or deadline - time.monotonic() < 1:
            fail(stage + "-timeout")
        retried = True
        mark(stage + "-retry")

def listing(kind):
    if not targeted:
        return inventory.get("devices", {}) if kind == "devices" else inventory[kind]
    try:
        items = json.loads(query(kind, "simctl", "list", "--json", kind))[kind]
        if kind == "devices":
            valid = isinstance(items, dict) and all(
                isinstance(group, list) and all(isinstance(d["udid"], str) for d in group)
                for group in items.values())
        else:
            valid = isinstance(items, list) and all(
                isinstance(d["identifier"], str) and
                (re.fullmatch(r"\d+(\.\d+)*", d["version"]) if kind == "runtimes" else isinstance(d["name"], str))
                for d in items)
    except (ValueError, KeyError, TypeError):
        valid = False
    if not valid:
        fail(kind + "-invalid")
    mark(kind + "-ok")
    return items

if targeted:
    if query("sdk", "--sdk", "iphonesimulator", "--show-sdk-version").strip() != sys.argv[2].encode():
        fail("sdk-mismatch")
    mark("sdk-ok")
else:
    with open(sys.argv[1], encoding="utf-8") as source:
        inventory = json.load(source)
runtimes = [runtime for runtime in listing("runtimes")
            if runtime.get("isAvailable") is True and runtime["identifier"].startswith("com.apple.CoreSimulator.SimRuntime.iOS-")]

def version_components(version):
    return tuple(map(int, version.split(".")))

# Build and run on the same SDK line. Picking the newest runtime independently
# mixed the iOS 18.5 SDK with iOS 26.2 and its different SimMetalHost.
sdk_line = version_components(sys.argv[2])[:2]
compatible = [runtime for runtime in runtimes if version_components(runtime["version"])[:2] == sdk_line]
if targeted:
    prefix = "com.apple.CoreSimulator.SimRuntime.iOS-" + "-".join(map(str, sdk_line))
    compatible = [r for r in compatible if re.fullmatch(re.escape(prefix) + r"(-\d+)*", r["identifier"])]
if not compatible:
    if targeted:
        fail("runtime-unavailable")
    installed = ", ".join(runtime["version"] for runtime in runtimes) or "none"
    sys.exit(f"No iOS Simulator runtime for SDK {sys.argv[2]}; available iOS runtimes: {installed}")
runtime = max(compatible, key=lambda item: version_components(item["version"]))
if targeted and os.environ.get("MSC_SIM_DISPOSABLE") == "1":
    groups = listing("devices")
    supported = {item.get("identifier") if isinstance(item, dict) else item
                 for item in runtime.get("supportedDeviceTypes") or []}
    if not supported:
        supported = {d.get("deviceTypeIdentifier") for d in groups.get(runtime["identifier"], [])
                     if d.get("isAvailable") is True}
    types = {t["identifier"] for t in listing("devicetypes")}
    for model in ("17", "17e", "18-Pro", "18-Pro-Max", "Air"):
        candidate = "com.apple.CoreSimulator.SimDeviceType.iPhone-" + model
        if candidate in supported and candidate in types:
            # Keep the pre-create IDs private, including devices on other runtimes.
            prior = ",".join(d["udid"].lower() for group in groups.values() for d in group)
            print(candidate, runtime["identifier"], "-", prior)
            sys.exit(0)
    fail("no-compatible-type")
if sys.argv[3] == "1":
    devices = listing("devices").get(runtime["identifier"], [])
    preferred_names = ("iPhone 17", "iPhone 17e", "iPhone 18 Pro", "iPhone 18 Pro Max", "iPhone Air")
    uuid = r"[0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}"
    existing = next((item for state in ("Booted", "Shutdown") for name in preferred_names for item in devices
                     if item.get("name") == name and item.get("isAvailable") is True
                     and item.get("state") == state
                     and re.fullmatch(uuid, item.get("udid", ""))), None)
    if existing is not None:
        route = "existing-booted" if existing["state"] == "Booted" else "existing-shutdown"
        print(route, runtime["identifier"], existing["udid"])
        sys.exit(0)
iphone_types = [item["identifier"] for item in listing("devicetypes")
                if item["name"].startswith("iPhone")]
preferred = [f"com.apple.CoreSimulator.SimDeviceType.iPhone-{model}" for model in ("16-Pro", "17-Pro", "16", "17")]
device_type = next((item for item in preferred if item in iphone_types), None)
if sys.argv[3] == "1":
    supported = {item.get("identifier") if isinstance(item, dict) else item
                 for item in (runtime.get("supportedDeviceTypes") or [])
                 if isinstance(item,(dict,str))}
    alternatives = ("17","18-Pro","17e","18-Pro-Max","Air")
    candidate = next((ident for model in alternatives
                      if (ident := f"com.apple.CoreSimulator.SimDeviceType.iPhone-{model}") in supported
                      and ident in iphone_types and ident != device_type), None)
    if device_type is None or candidate is None:
        print("no-distinct-route - -")
        sys.exit(0)
    print(candidate, runtime["identifier"], "-")
    sys.exit(0)
if device_type is None:
    sys.exit("No supported iPhone device type for gameplay capture")
print(device_type, runtime["identifier"], "-")
PY
) || inventory_failure "$?"
read -r device_type runtime existing_device prior <<< "$selection"
if [[ "$device_type" == no-distinct-route ]]; then
    printf 'Simulator control: no-distinct-route\n' >&3
    exit 1
fi
printf 'Simulator SDK=%s runtime=%s type=%s\n' "$sdk_version" "$runtime" "$device_type"
if [[ "$device_type" == existing-* ]]; then
    printf 'Simulator route: %s\n' "$device_type"
    device="$existing_device"
else
    printf 'Simulator checkpoint: create\n' >&3
    if [[ "$disposable" == 1 || "${MSC_SIM_USE_EXISTING:-0}" == 1 ]]; then
        printf 'Simulator route: create-distinct-supported\n'
        create_status=0
        created=$(run_bounded 45 xcrun simctl create 'Mini Street City Capture' "$device_type" "$runtime") || create_status=$?
        if [[ "$create_status" != 0 ]]; then
            if [[ "$create_status" == 124 ]]; then printf 'Simulator control: create-timeout\n' >&3; else printf 'Simulator control: create-rejected\n' >&3; fi
            exit 1
        fi
    else
        created=$(run_bounded 45 xcrun simctl create 'Mini Street City Capture' "$device_type" "$runtime")
    fi
    if [[ ! "$created" =~ ^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$ ]]; then
        printf 'Simulator control: create-rejected\n' >&3
        exit 1
    fi
    if [[ "$disposable" == 1 ]]; then
        # Do not arm the EXIT trap for any UUID that existed before create.
        key=$(printf '%s' "$created" | tr 'A-F' 'a-f')
        if [[ ",$prior," == *",$key,"* ]]; then
            printf 'Simulator control: create-rejected\n' >&3
            exit 1
        fi
        printf 'Simulator boot: disposable\n' >&3
    fi
    device="$created"
fi
# In CI the wrapper owns a bounded teardown after publishing the result.
if [[ -n "${MSC_SIM_DEVICE_STATE:-}" ]]; then
    printf '%s\n' "$device" > "$MSC_SIM_DEVICE_STATE"
fi
printf 'Simulator checkpoint: boot\n' >&3
if [[ "$disposable" == 1 || "${MSC_SIM_USE_EXISTING:-0}" == 1 ]]; then
    boot_status=0
    if [[ "$device_type" != existing-booted ]]; then
        run_bounded 45 xcrun simctl boot "$device" || boot_status=$?
    fi
    if [[ "$boot_status" != 0 ]]; then
        if [[ "$boot_status" == 124 ]]; then printf 'Simulator control: boot-timeout\n' >&3; else printf 'Simulator control: boot-rejected\n' >&3; fi
        exit 1
    fi
else
    run_bounded 45 xcrun simctl boot "$device"
fi
printf 'Simulator checkpoint: boot-status\n' >&3
if [[ "$disposable" == 1 || "${MSC_SIM_USE_EXISTING:-0}" == 1 ]]; then
    boot_status=0
    if [[ "$disposable" == 1 ]]; then
        # One boot only. Split the 180 s monitor budget across 90 + 15 + 75.
        run_bounded 90 xcrun simctl bootstatus "$device" || boot_status=$?
        if [[ "$boot_status" == 124 ]]; then
            printf 'Simulator boot: monitor-timeout\n' >&3
            probe_status=0
            run_bounded 15 ready "$device" "$runtime" com.apple.Preferences || probe_status=$?
            case "$probe_status" in
                0) printf 'Simulator boot: monitor-retry\n' >&3 ;;
                2) printf 'Simulator boot: device-unavailable\n' >&3; exit 1 ;;
                124) printf 'Simulator boot: probe-timeout\n' >&3; exit 1 ;;
                *) printf 'Simulator boot: settings-unavailable\n' >&3; exit 1 ;;
            esac
            boot_status=0
            run_bounded 75 xcrun simctl bootstatus "$device" || boot_status=$?
        fi
    else
        run_bounded 180 xcrun simctl bootstatus "$device" -b || boot_status=$?
    fi
    if [[ "$boot_status" != 0 ]]; then
        if [[ "$boot_status" == 124 ]]; then printf 'Simulator control: boot-status-timeout\n' >&3; else printf 'Simulator control: boot-status-rejected\n' >&3; fi
        exit 1
    fi
else
    run_bounded 180 xcrun simctl bootstatus "$device" -b
fi
if [[ "${MSC_SIM_CONTROL:-0}" == 1 || "$control_only" == 1 ]]; then
    printf 'Simulator checkpoint: control\n' >&3
    control_bundle=com.apple.Preferences
    control_status=0
    run_bounded 15 ready "$device" "$runtime" "$control_bundle" > /dev/null 2>&1 || control_status=$?
    if [[ "$control_status" == 124 ]]; then
        printf 'Simulator control: inventory-timeout\n' >&3
        exit 1
    elif [[ "$control_status" == 2 ]]; then
        printf 'Simulator control: device-unavailable\n' >&3
        exit 1
    elif [[ "$control_status" != 0 ]]; then
        printf 'Simulator control: unavailable\n' >&3
        exit 1
    fi
    run_bounded 20 launch "$device" "$control_bundle" || control_status=$?
    if [[ "$control_status" == 124 ]]; then
        printf 'Simulator control: launch-timeout\n' >&3
        exit 1
    elif [[ "$control_status" == 4 ]]; then
        printf 'Simulator control: pid-unconfirmed\n' >&3
        exit 1
    elif [[ "$control_status" != 0 ]]; then
        printf 'Simulator control: launch-rejected\n' >&3
        exit 1
    fi
    run_bounded 12 xcrun simctl terminate "$device" "$control_bundle" > /dev/null 2>&1 || control_status=$?
    if [[ "$control_status" == 124 ]]; then
        printf 'Simulator control: termination-timeout\n' >&3
        exit 1
    elif [[ "$control_status" != 0 ]]; then
        printf 'Simulator control: termination-rejected\n' >&3
        exit 1
    fi
    printf 'Simulator control: passed\n' >&3
fi
[[ "$control_only" != 1 ]] || exit 0
if [[ "$app" == --build ]]; then
    app="$scratch/build/Build/Products/Debug-iphonesimulator/MiniStreetCity.app"
    if ! run_bounded 240 xcodebuild -project MiniStreetCity.xcodeproj -scheme MiniStreetCity \
        -configuration Debug -destination "platform=iOS Simulator,id=$device" -derivedDataPath "$scratch/build" \
        CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= build || [[ ! -d "$app" ]]; then
        printf 'Simulator compilation failed.\n' >&3
        exit 1
    fi
    printf 'Unsigned simulator compilation passed.\n' >&3
fi
bundle=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")
printf 'Simulator checkpoint: install\n' >&3
run_bounded 90 xcrun simctl install "$device" "$app"
printf 'Simulator checkpoint: container\n' >&3
container=$(run_bounded 25 xcrun simctl get_app_container "$device" "$bundle" data)
[[ "$container" == /* && "$container" != / && -d "$container" ]] || exit 1
receipt="$container/Documents/ministreet-capture-ready.txt"
progress="$container/Documents/ministreet-capture-progress.txt"
failed=0

walking_progress="$container/tmp/ministreet-walking-checkpoints.txt"
walking_watch="$container/tmp/ministreet-walking-watch.txt"
walking_cutoff="$container/tmp/ministreet-walking-cutoff"

walking_marked() {
    [[ "$walking_marks" == *$'\n'"$1"$'\n'* ]]
}

report_walking() {
    local label gate watch= stack result=missing
    # Latch the result before reading diagnostics. A receipt arriving during reporting is late.
    if [[ -s "$receipt" ]]; then result=ready; elif [[ -e "$receipt" ]]; then result=empty; fi
    walking_marks=
    if [[ -f "$walking_progress" ]]; then
        walking_marks=$'\n'$(<"$walking_progress")$'\n'
    fi
    # Iterate over constants, never echo the file or arbitrary lines from it.
    for label in walk-reset walk-update walk-draw walk-events walk-audio walk-timing walk-hud walk-report \
                 walk-suspended walk-resumed walk-reset-again walk-menu walk-invalid-delta walk-gap-1s \
                 walk-ticks-1 walk-ticks-2 walk-ticks-4 walk-ticks-8 walk-ticks-13 walk-ticks-30 walk-ticks-60 \
                 walk-capped-1 walk-capped-4 walk-sim-100 walk-sim-300 walk-sim-600 \
                 walk-waiting walk-elapsed walk-strides walk-position walk-companions \
                 walk-ready walk-assets walk-write walk-written; do
        if walking_marked "$label"; then
            printf 'Simulator app checkpoint: %s\n' "$label" >&3
        fi
    done
    for gate in elapsed strides position companions; do
        if walking_marked "walk-$gate-unmet"; then
            printf 'Simulator walking: %s-unmet\n' "$gate" >&3
        fi
    done
    if [[ "$result" != ready ]]; then
        if [[ ! -s "$walking_watch" ]]; then
            printf 'Simulator walking watch: unseen\n' >&3
        else
            watch=$'\n'$(<"$walking_watch")$'\n'
        fi
        local measurements=(awaiting-first steps-{0..13} caps-{0..13}
            time-{init,scene,load,first,inside,outside,tick,gap,draw,lost}-{lt100ms,ge100ms,ge1s,ge5s,ge15s,ge30s,ge45s,ge60s})
        if [[ "$watch" != *$'\nafter-cutoff\n'* ]]; then
            if [[ -n "$watch" ]]; then printf 'Simulator walking watch: stale\n' >&3; fi
            for label in "${measurements[@]}"; do
                if [[ "$watch" == *$'\n'"$label"$'\n'* ]]; then
                    printf 'Simulator walking history: %s\n' "$label" >&3
                fi
                if walking_marked "$label"; then
                    printf 'Simulator walking milestone: %s\n' "$label" >&3
                fi
            done
            watch= # Never diagnose a current stall from historical liveness flags.
        else
            for label in "${measurements[@]}" \
                 progress steady between main-live main-pending walk-suspended walk-resumed \
                         loop-callback loop-exit loop-return loop-timers loop-sources loop-prewait loop-wait loop-wake loop-moving loop-still \
                         walk-callback walk-reset walk-reset-again walk-gap-1s walk-waiting walk-ready \
                         walk-update walk-draw walk-events walk-audio walk-timing walk-hud walk-report \
                         walk-assets walk-write walk-menu walk-invalid-delta; do
                if [[ "$watch" == *$'\n'"$label"$'\n'* ]]; then
                    printf 'Simulator walking watch: %s\n' "$label" >&3
                fi
                if [[ "$label" == walk-* && "$watch" == *$'\n'"slow-$label"$'\n'* ]]; then
                    printf 'Simulator walking watch: slow-%s\n' "$label" >&3
                fi
            done
        fi
    fi
    if walking_marked walk-write-failed; then
        printf 'Simulator walking: receipt-write-failed\n' >&3
        [[ "$result" == ready ]] || exit 1
    elif [[ "$result" != ready ]]; then
        if [[ "$result" == empty ]]; then
            printf 'Simulator walking: receipt-empty\n' >&3
        elif walking_marked walk-written; then
            printf 'Simulator walking: receipt-missing\n' >&3
        else
            printf 'Simulator walking: receipt-timeout\n' >&3
            # The failure is final. A late receipt cannot turn this into a pass.
            if [[ "$watch" == *$'\nsteady\n'* && "$watch" == *$'\nmain-pending\n'* ]]; then
                stack=$(run_bounded 4 walking-stack "$device" "$previous_pid") || stack=
                for label in drawable command-wait metal commit reality animation sync other unavailable; do
                    if [[ " ${stack:-unavailable} " == *" $label "* ]]; then
                        printf 'Simulator walking watch: stack-%s\n' "$label" >&3
                    fi
                done
            fi
        fi
        exit 1
    fi
}

capture_diagnostics() {
    local stage=$1
    local report_dir
    local predicate='process == "MiniStreetCity" OR eventMessage CONTAINS[c] "com.ministreetcity.game" OR eventMessage CONTAINS[c] "Jetsam"'
    tail -n 40 "$output/$stage-launch.txt" >&2
    run_bounded 20 xcrun simctl spawn "$device" log show --last 3m --style compact --predicate "$predicate" \
        > "$output/$stage-system.log" 2>&1 || true
    tail -n 60 "$output/$stage-system.log" >&2
    if grep -q 'Connection to SimMetalHost.*was lost' "$output/$stage-system.log" && [[ -x /usr/bin/log ]]; then
        run_bounded 20 /usr/bin/log show --last 3m --style compact --predicate 'process == "SimMetalHost"' \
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

stages=(walking parked driving boarding alighting damage boss collapse)
vehicle_stages=(gclass lada zhiguli monster-jeep)
case "${3:-}" in
    "") ;;
    all) stages+=("${vehicle_stages[@]}") ;;
    walking|gclass|lada|zhiguli|monster-jeep) stages=("$3") ;;
    *) echo "Unknown gameplay capture: $3" >&2; exit 2 ;;
esac
previous_pid=""
for stage in "${stages[@]}"; do
    rm -f "$receipt" "$progress"
    launch_output="$output/$stage-launch.txt"
    if ((walking_smoke)); then
        rm -f "$walking_progress" "$walking_watch" "$walking_cutoff"
        launch_output=/dev/null
    fi
    last_app_checkpoint=
    touch "$scratch/$stage.started"
    printf 'Launching capture %s\n' "$stage"
    # The simctl console stream can end independently of the launched application.
    # Treat a successful launch command as setup only; the app must write a fresh receipt.
    printf 'Simulator checkpoint: app-launch\n' >&3
    if SIMCTL_CHILD_MINISTREET_CAPTURE="$stage" \
        run_bounded 60 launch "$device" "$bundle" "$previous_pid" "$scratch/launched.pid" > "$launch_output" 2>&1; then
        previous_pid=$(<"$scratch/launched.pid")
    else
        launch_exit=$?
        if ((walking_smoke)); then
            if [[ "$launch_exit" == 124 ]]; then
                printf 'Simulator walking: launch-timeout\n' >&3
            else
                printf 'Simulator walking: launch-rejected\n' >&3
            fi
            exit 1
        fi
        if [[ "$launch_exit" == 124 ]]; then
            printf 'Simulator launch command timed out\n' >&2
        elif [[ "$launch_exit" == 3 ]]; then
            printf 'Simulator replacement launch option unavailable\n' >&2
        elif [[ "$launch_exit" == 4 ]]; then
            printf 'Simulator launch did not return a fresh process\n' >&2
        fi
        printf 'Simulator launch rejected during the %s capture (simctl status %s)\n' "$stage" "$launch_exit" | \
            tee "$output/$stage.txt" >&2
        capture_diagnostics "$stage"
        exit 1
    fi

    printf 'Simulator checkpoint: await-receipt\n' >&3
    limit=60
    if [[ "$stage" == collapse ]]; then limit=120; fi
    for ((second = 0; second < limit; second++)); do
        if ((walking_smoke && second == limit - 7)); then touch "$walking_cutoff"; fi
        if [[ -s "$progress" ]]; then
            app_checkpoint=$(<"$progress")
            case "$app_checkpoint" in
                view-loaded|scene-started|scene-lighting|scene-city|scene-bossArt|scene-primaryCar|scene-fleet|scene-companions|scene-pedestriansAndAttach|initial-draw-finished|first-active-frame)
                    if [[ "$app_checkpoint" != "$last_app_checkpoint" ]]; then
                        printf 'Simulator app checkpoint: %s\n' "$app_checkpoint" >&3
                        if ((walking_smoke)) && [[ "$app_checkpoint" == first-active-frame ]]; then
                            # First poll that sees the marker after launch returns.
                            for threshold in 45 30 15 5 1 0; do
                                if ((second >= threshold)); then
                                    printf 'Simulator walking watch: first-poll-%s\n' "$threshold" >&3
                                    break
                                fi
                            done
                        fi
                        if ((walking_smoke && second >= 45)) && [[ "$app_checkpoint" == first-active-frame ]]; then
                            printf 'Simulator app checkpoint: walk-active-late\n' >&3
                        fi
                        last_app_checkpoint=$app_checkpoint
                    fi
                    ;;
            esac
        fi
        if [[ -s "$receipt" ]]; then break; fi
        sleep 1
    done

    if ((walking_smoke)); then
        report_walking
    elif [[ ! -s "$receipt" ]]; then
        printf 'failed %s: no gameplay receipt\n' "$stage" | tee "$output/$stage.txt" >&2
        capture_diagnostics "$stage"
        exit 1
    fi
    printf 'Simulator checkpoint: receipt-seen\n' >&3
    if ! receipt_text=$(cat "$receipt"); then
        if ((walking_smoke)); then printf 'Simulator walking: receipt-unreadable\n' >&3; fi
        exit 1
    fi
    if ((!walking_smoke)); then
        printf '%s\n' "$receipt_text" > "$output/$stage.txt"
    fi
    # Keep all existing resource checks in the receipt-only smoke.
    if [[ "$receipt_text" != "ready $stage" && "$receipt_text" != "ready $stage "* ]]; then
        if ((walking_smoke)); then printf 'Simulator walking: receipt-rejected\n' >&3; fi
        failed=1
    fi
    failed_before_assets=$failed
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
    if [[ " $receipt_text " != *" coastalBuildings=21 "* ]]; then
        echo "Expected 21 imported coastal buildings with both detail levels" >&2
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
    if [[ "$receipt_text" != *"monsterJeepAsset=monster-jeep monsterJeepMaterials=true "* ]]; then
        echo "Monster jeep import or damage material bindings are missing" >&2
        failed=1
    fi
    case "$stage" in
        gclass|lada|zhiguli|monster-jeep)
            if [[ "$receipt_text" != "ready $stage rollingWheels=4 damageCycle=true "* ]]; then
                echo "$stage wheel motion or cosmetic damage/reset cycle failed" >&2
                failed=1
            fi
            ;;
    esac
    if [[ "$receipt_text" != *"streetWheels=true streetWheelCount=16"* ]]; then
        echo "Street vehicle wheel groups missing" >&2
        failed=1
    fi
    if [[ " $receipt_text " != *" bentleyWheelCount=4 "* ||
          " $receipt_text " != *" ferrariWheelCount=4 "* ||
          " $receipt_text " != *" ferrariImported=true "* ||
          " $receipt_text " != *" ferrariMaterials=true "* ||
          " $receipt_text " != *" bentleyMaterials=true "* ]]; then
        echo "Ferrari/Bentley original-model wheel or damage bindings missing" >&2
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
    if ((walking_smoke && failed && !failed_before_assets)); then
        printf 'Simulator walking: asset-check-failed\n' >&3
    fi
    failed_before_metrics=$failed
    if [[ ! "$receipt_text" =~ callbackSamples=([0-9]+) ]] || (( BASH_REMATCH[1] < 1 )); then
        echo "Frame callback metrics missing" >&2
        failed=1
    fi
    if [[ "$receipt_text" != *"startupSamples="* || "$receipt_text" != *"steadySamples="* ]]; then
        echo "Separate startup and steady-state timing missing" >&2
        failed=1
    fi
    if ((walking_smoke && failed && !failed_before_metrics)); then
        printf 'Simulator walking: timing-check-failed\n' >&3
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
    if ((!walking_smoke)); then
        sleep 1
        printf 'Simulator checkpoint: screenshot\n' >&3
        if ! run_bounded 30 xcrun simctl io "$device" screenshot "$output/$stage.png"; then
            printf 'Screenshot failed during the %s capture\n' "$stage" >&2
            capture_diagnostics "$stage"
            exit 1
        fi
        screenshot="$output/$stage.png"
        test -s "$screenshot"
        width=$(sips -g pixelWidth "$screenshot" | awk '/pixelWidth:/ {print $2}')
        height=$(sips -g pixelHeight "$screenshot" | awk '/pixelHeight:/ {print $2}')
        if ((height > width)); then
            sips --rotate 270 "$screenshot" >/dev/null
        fi
    fi
    final_stage=${stages[${#stages[@]}-1]}
    if [[ "$stage" == "$final_stage" && -z "${MSC_SIM_DEVICE_STATE:-}" ]]; then
        printf 'Simulator checkpoint: terminate\n' >&3
        if ! run_bounded 12 xcrun simctl terminate "$device" "$bundle"; then
            if ((walking_smoke)); then printf 'Simulator walking: termination-failed\n' >&3; fi
            printf 'Simulator scenario termination did not finish cleanly\n' >&2
            exit 1
        fi
    fi
done
if ((failed == 0)); then printf 'Simulator checkpoint: capture-complete\n' >&3; fi
exit "$failed"
