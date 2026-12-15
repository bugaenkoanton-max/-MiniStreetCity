# MiniStreetCity 0.9.4 (89): release acceptance

Runtime candidate: `6ecc3abd9325e54220d5d9efc8f242233091eb9a`. This document changes no runtime files. The latest verified Linux run for this SHA passed **179 Debug and 178 Release** tests. The last verified simulator build is **0.8.16 (77)**, not this candidate. Do not mark this candidate release-ready from Linux results or earlier simulator evidence.

## One batch on a Mac with Xcode

Use a checked-out candidate with no local runtime changes. If the source SHA has changed, record the new SHA and repeat only the checks affected before treating existing evidence as current.

```bash
set -eu
git rev-parse HEAD
xcodebuild -version
BUILD_ROOT="$(mktemp -d)"
xcodebuild -project MiniStreetCity.xcodeproj -scheme MiniStreetCity \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$BUILD_ROOT/simulator" CODE_SIGNING_ALLOWED=NO build
bash Tools/capture-gameplay.sh \
  "$BUILD_ROOT/simulator/Build/Products/Debug-iphonesimulator/MiniStreetCity.app" \
  "$BUILD_ROOT/gameplay" all
```

Keep the build log and the 12 scenario receipts and screenshots from that run. Inspect assets, camera, HUD, input and landscape layout. In the same session verify pause/resume and restart, and spot-check the cumulative fixes: camera beside walls and roofs, entering and leaving near adjacent vehicles, traffic yielding and then pulling over, and visual wheel/rotor motion. Record pass or fail per check. A missing receipt or failed runtime import is not a pass. Do not repeat a successful run against unchanged source.

## Device gate

When an authorized physical iPhone and a signed development route are available, check launch, touch controls, background/foreground, visuals and stable gameplay. Record device, OS, precise runtime SHA and elapsed intervals and identify the FPS measurement source. Simulator captures are not physical-iPhone FPS evidence. No IPA, paid CI or merge is authorized by this checklist. Owner acceptance is a separate step; do not request a review of intermediate builds.

Current blocker: Xcode and an available iPhone were not present in the connected Linux environment. No unverified results are claimed.
