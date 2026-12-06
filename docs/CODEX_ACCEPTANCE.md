# Remaining specialist acceptance — simulator baseline 0.8.16 (77)

Do one task per session. Use one agent by default. Read AGENTS.md, the current checkpoint and the relevant stage spec only. Preserve native Swift/RealityKit, existing gameplay, offline packaging, and the red Mustang. No final release tag yet.

Integration baseline: all 12 scenarios passed on iOS 18.5 in [run `47120780627`](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/47120780627). Keep `Tools/capture-gameplay.sh` in `all` mode on a simulator runtime from the active SDK line. Preserve walking, parked, driving, boarding, alighting, damage, boss and collapse, plus G-Class, Lada, Zhiguli and monster jeep. Each street vehicle must report the intended asset, paint/glass/lamp bindings, four rolling wheels and damage restoration. A missing receipt or early exit remains a failure. The next art stage is character appearance and seating.

## A. Giant monster
- Preserve the verified textured reptile and its articulated jaw, legs, arms and tail. Improve clarity of movement and attacks where gameplay evidence identifies a problem. Preserve mission damage, radius, navigation, ten strikes per ordinary building, reward, countdown and three aggression phases.
- Verify actual close-up front/side/back renders and an unobstructed gameplay frame. Show walking, tail sweep, breath, shove and defeat, with grounded foot contact and non-graphic effects. Compare against the 0.8.3 collapse and boss frames. Do not accept a collection of crude primitive limbs as final art.
- Record model provenance/license, dimensions, material/texture budgets and animation clips. Run relevant core tests and one cumulative iOS capture after integration. Do not substitute generated concept art for a playable model.

## B. Character appearance and contact
- Build 82 revises Roma’s upper teeth, gums and smile. The game model shows more upper enamel in the same seated studio view as build 81. The neutral studio view keeps the teeth covered. Review likeness, the regularity of the teeth, the drape of the brim and the smile under game lighting on iPhone. Danya, Tolik and actual seat and door contact remain outstanding. Build 77 is the last simulator baseline.
- From build 76 the Walking fixture exercises the normal joystick across both gait transitions and checks that stride time transfers to each incoming clip. Inspect foot sliding and left/right support in motion on iPhone. A simulator receipt establishes controller behavior.
- Use user-supplied reference photos privately, never commit the photos. Three 12-year-old characters, height 150–160 cm, yellow bucket hats, Danya slim, Tolik sturdy, Roma fuller.
- Compare actual face and clothing renders from multiple angles. Preserve three seating anchors: Danya driver, Tolik front, Roma rear. Verify hand/foot/seat contact and six clips (idle, walk, run, seated, boarding, alighting). No body clipping through doors; no claim of likeness without review.

## C. Transport and environment
- Preserve the current red Mustang geometry, four wheels, door motion and seating. Verify that `helicopterAsset=light-helicopter` and both rotor pivots remain present. The tank requires `tankAsset=battle-tank`, `tankTrackLinks=80` and valid turret and barrel pivots. Review track travel in both directions, ground contact, turret motion, and recoil in gameplay. Check helicopter takeoff, landing and cockpit visibility. Continue replacing remaining primitive vehicles with licensed assets.
- Improve facade/roof variety, sidewalks, furnishings, vegetation and natural sunny appearance. Preserve lot indices, clearances and existing textures/normal maps. Do not change the city layout without verifying destruction/collision.
- Improve building collapse debris and breath effects; use bounded resources rather than unlimited particles. Compare actual before/after gameplay, not palette changes alone.

## D. Performance and delivery
- Verified baseline: [0.8.16 (77) run and captures](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/47120780627) and its [unsigned IPA artifact](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/47120780627/artifacts/15731631093). Preserve all 12 successful checks, including boss and helicopter import. Use `bossImport` to diagnose a boss fallback.
- 0.8.8 simulator setup median was 3,243.5 ms across eight scenario launches (3,007–6,031 ms). The 0.8.7 median was 3,473.5 ms (2,972–5,643 ms). The fixtures use different scenes. Compare equivalent receipts and distinguish CPU setup, simulator callbacks and device display/GPU timing.
- On target iPhone, record at least three cold launches and three warm launches separately; report median and worst setup/first-interactive frame, memory, thermal state, device and iOS version. Measure 60-second walking, driving and boss combat windows with displayed-frame or GPU timing when available. Target stable 60 FPS, p95 frame time near 16.7 ms; report actual measurements and stalls rather than claiming success if target missed. Preserve appearance and gameplay when optimizing. User device testing and signing are required, not available through simulator CI.
- Before delivery: all core tests, eight mandatory simulator scenarios (including red paint, seat rigs, damage, destruction, clear sky and facade textures for 0.8.4+), resource integrity and version/build validation. Confirm signed installation via user's AltStore workflow, offline launch and gameplay, audio, restart and mission win/loss. No final release without acceptance.

Report commit, relevant test outcomes, actual images/metrics, remaining limitations, all seven stage percentages and next task. Avoid additional unrelated refactors or repeated full builds.
