# MiniStreetCity 0.9.4 (89): release acceptance

Runtime candidate: `aca651d1e3f8706074e94f3efa403c47f68caa3e`. This document changes no runtime files. The latest verified Linux run for this SHA passed **182 Debug and 181 Release** tests. The last verified simulator build is **0.8.16 (77)**, not this candidate. Do not mark this candidate release-ready from Linux results or earlier simulator evidence.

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

Keep the build log and the 12 scenario receipts and screenshots from that run. Inspect assets, camera, HUD, input and landscape layout. In the same session verify pause/resume and restart, and spot-check the cumulative fixes: camera beside walls and roofs, entering and leaving near adjacent vehicles, traffic yielding and then pulling over, compact side exit when the usual positions are blocked, and visual wheel/rotor motion. Record pass or fail per check. A missing receipt or failed runtime import is not a pass. The capture workflow must reject an unexpected bundle version or build before it writes a receipt. A startup-only receipt with no steady samples is not evidence of sustained FPS. Do not repeat a successful run against unchanged source.

## Device gate

When an authorized physical iPhone and a signed development route are available, check launch, touch controls, background/foreground, visuals and stable gameplay. Record device, OS, precise runtime SHA and elapsed intervals and identify the FPS measurement source. Simulator captures are not physical-iPhone FPS evidence. No IPA, paid CI or merge is authorized by this checklist. Owner acceptance is a separate step; do not request a review of intermediate builds.

Current blocker: Xcode and an available iPhone were not present in the connected Linux environment. No unverified results are claimed.

## Release gates

Status is based on evidence, not a percent estimate. Recheck only gates that a later change can affect. The standing pause on reworking likenesses applies; this checklist does not authorize new personal assets or a redesign.

| Gate | Pass evidence | Current |
|---|---|---|
| Core behavior | Linux Debug and Release regression suites for the exact runtime source | Passed on Linux: 182 / 181 |
| Startup and render | Clean Xcode build, app boot, 12 simulator captures for the exact revision, no unexpected exits | Unverified |
| Art and animation | Inspect expected city materials, landmarks, vehicles, existing occupants, skies and movement in those captures and the device pass | Three vehicle archives passed local checks; iOS appearance unverified |
| Input, physics and audio | Walk, drive, board and exit, turn, pause/resume/restart, verify sound continuity and responsiveness | Core tests passed; simulator and device unverified |
| Complete game loop | Run the existing encounter and outcomes end to end, verify timer, result and restart | Core paths tested; end-to-end iOS playthrough unverified |
| Performance | Record real iPhone model, OS, revision, frame timing and observed stutters during walking, driving and the main scenario | Not measured |
| Installable candidate | Explicit signing method, verified checksum, install and cold launch on authorized iPhone; no public IPA | Pending |
| Owner acceptance | Send the single technically checked candidate and evidence; record the owner’s final test separately | Pending |

## Public infrastructure gate (separate from the game)

Keep the original private until all fetched refs and historical objects, archived reference material, old Actions logs/artifacts and Releases are checked, third-party permissions are confirmed, and branch protections are verified. A search index, a snapshot of one branch or a scanner with unresolved findings does not clear publication. Branch names, logs, artifacts and old commits can become visible. No raw player/character reference may be published. If a complete mirror cannot be obtained, report the blocker; do not change visibility.

Only after approval conditions pass, manually dispatch the exact reviewed candidate, standard `macos-15`, no preview assets and no IPA. The candidate workflow does not upload raw simulator logs, screenshots, character-preview assets or IPA on public runs; use a private reviewed route for detailed evidence and final installation. Do not dispatch the obsolete default-branch workflows. Before changing visibility, review branch-specific release automation: the legacy Unity pipeline on `main` can publish an unsigned IPA as a prerelease if manually dispatched. Disable or guard obsolete publication paths before opening, and do not treat the checks on this candidate branch as protection for other branches. Public traffic monitoring begins only after verified publication.
