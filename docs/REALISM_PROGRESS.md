# Mini Street City — checkpoint
Updated: 2026-12-01

Documentation modularized; stage 1 gameplay code is now under development. Existing Mustang visual progress was reported by the user; no fresh device verification in this task.

| Stage | Status |
|---|---|
| 1 | In progress — mission core, scene/HUD, destructible buildings and bounded pursuit passed Swift tests and iOS compilation; device playtest pending |
| 2 | In progress — 0.6.2 preview passed five simulator captures; photo likeness and device visual checks pending |
| 3 | In progress — 0.6.4 tested LOD, new storefront/vegetation pass pending CI and visual review |
| 4 | In progress — original articulated tank/helicopter intermediate models, motion and camera aim; CI pending |
| 5 | Pending |
| 6 | Pending |
| 7 | Pending |

Next: verify stage 4 articulated vehicle build; licensed replacement models, sound, weapon variety and device review remain. Stage 3 visual review, stage 2 photos and stage 1 device balance remain open. Do not rewrite the existing BossMission core or GameState integration unless a concrete test failure requires a fix. After each work session append actual changes, commit IDs, tests/build results, blockers and the next concrete action. Never mark untested work complete.

## 2026-12-01 — Stage 1 checkpoint (ChatGPT)
- Inspected GameState, CityLayout, CityScene, CityArt, CityExtras, CityHUD, GameViewController, existing tests, and iOS workflow. Existing release remains 0.6.0 (14). Existing enemies are robot/drone-like figures; the old wandering rex is rendered separately.
- Added GameCore/BossMission.swift (1beb1dc1f1f8627e8e52200dd1de0aa714cee39b): configurable 600-second timer, boss HP, building HP, sequential targets and tail/fire/shove attacks, health-based attack tempo, city survival, win/loss, reward. A 100-HP building takes ten standard hits. Timeout defeat remains configurable, not separately approved by user. Reward and weapon damage values are provisional balancing choices.
- Added five pure Swift tests (35e59cb4363fcfdcbc7ad259cbc2dc8a6facf0fe). All five passed locally in an isolated Linux Swift package using the same mission source and tests (module name adapted); no full repository or iOS tests run.
- Opt-in GameState(bossMissionEnabled: true) integration (f8db32e1907041345a4cde4c7711b04ac543b1f2): removes legacy enemy spawns in this mode, advances mission clock, uses existing fire input and weapon purchase upgrade, supports tank/helicopter firing and rewards. Added two integration tests (c4c6fab887a8d8b8b4a3e642e05c5736353b44), not yet executed. Existing GameState() default and actual app behavior remain unchanged so the current playable release is not broken by an invisible boss.
- Remaining: visually replace old rex with legal boss model or explicitly temporary original proxy, implement pursuit and attack cues, associate independently renderable buildings (CityArt currently batches building geometry; landmark entities need handling), synchronize damage/collapse and collision geometry, HUD countdown/boss health/city percentage/outcome, helicopter fire button, enable boss mode in GameViewController including restart; check mission balance, run full Swift tests and iOS CI. Existing iOS workflow's push filters do not include this branch; manual dispatch or a narrowly scoped CI change is needed. No new IPA, no device FPS verification.
- Do not redo completed core work. Begin with scene/HUD integration and tests; preserve Mustang and character assets.

## 2026-12-01 — Stage 1 integration checkpoint
- Enabled boss mode in the app and restart; old enemy spawns and wandering rex are disabled in this mode. Added timer, boss HP, surviving city percentage, mission result and helicopter fire controls.
- Split existing building material meshes into per-building groups, retaining existing geometry; landmark groups use matching IDs. Destroyed buildings disappear and are removed from GameState collision layout; scene camera uses updated layout. Brief temporary impact/fire visuals added.
- Added original low-detail BossPreview solely for functional testing, not final realism. Added simple proximity damage when the boss attacks; explicit pursuit, advanced attack animations, debris and final cinematic model remain pending. The existing Mustang and character assets were not edited.
- New integration has not yet been compiled on iOS or tested on device. Existing version number intentionally unchanged; no IPA or release published. Balance and full regression tests pending. All changes are limited to stage 1.

- Integration commit: 4726d5d12f358672189aadb73baa6f07df7b99a7; additional destruction/collision regression test: 263991fe9bd8b1ea7ed5da151e79347698d97f31. Existing iOS workflow branch filter updated in 9e63b112d9c93de19172aabcf0ec92b565deae0f to allow this branch's workflow-file push to trigger a verification build. No new run was visible on initial query; CI result remains unverified. No Codex used in this session.

## 2026-12-01 — Pursuit and attack warning checkpoint
- Previous integration CI run 46724099048 passed full Swift gameplay tests and bundled asset checks; iOS build was still running when checked.
- Added bounded pursuit (nearby player, up to five seconds before windup, 12-second recovery), a locked warning area with 0.9-second dodge window and non-graphic direct-strike damage. Boss resumes the city objective instead of chasing indefinitely. Airborne players above the existing altitude threshold are not ground pursuit targets. Provisional balance values subject to playtesting.
- Added scene warning/impact marker, stopped leg motion when boss stands still, and a basic shove lean. Temporary geometry retained; final model/animations and progressive debris remain stage 6. Added three deterministic pursuit/dodge/cooldown tests, not yet verified in CI.
- No character, Mustang or engine changes; no Codex used. Next: verify the new commit with Swift tests/iOS CI, then check real-device gameplay and balance before moving to stage 2.

- Follow-up: run 46724099048 completed the iOS Simulator compile, unsigned device compile, IPA validation/packaging and artifact upload successfully. Gameplay capture still running at last check. These results apply to commit 9e63b112, not the new pursuit commit a4096f95.
- Bumped development test build to 0.6.1 (15) so it is distinguishable on iPhone. No release tag or publication. Added branch-scoped CI concurrency to avoid overlapping future iOS verification builds, using the existing workflow-file push trigger to request a new validation of pursuit. Latest result pending.

## 2026-12-01 — Stage 2 preparation
- Stage 1 test build 0.6.1 (15), CI run 46724730635: full Swift tests, bundled resources, simulator and unsigned device compilation, IPA validation and artifact upload succeeded; device playtest and cinematic boss remain pending.
- Found existing character recipes used age sliders 0.47–0.52 (about 24–28 years per pinned upstream years mapping) and runtime heights 1.647/1.758/1.895 m; hats were baseball caps. Existing files remain untouched for the verified build.
- Updated exporter to actual age morph yearsToAge(12), provisional body builds, height targets Danya 1.53 m, Tolik 1.56 m, Roma 1.58 m, within user-specified 1.50–1.60 m. Generator calibrates height and rejects out-of-range output, not adult mesh scaling. Original yellow cloth bucket hat registered with pinned Ara generator. Existing face recipes are provisional, not photo likeness.
- Added separate read-only candidate GLB workflow using Ara commit 7c9659bab056642ccb79c5bdf5be09067ecb4803 and pinned data package 1.2.0. It only uploads candidate artifacts, does not alter bundled USDZ, Mustang or game runtime. Export and hat fit not yet verified. After successful candidate generation, convert to USDZ, measure seating/boarding offsets and check visual quality with photo references. No final likeness claimed. No Codex used.

## 2026-12-01 — Character candidate export verified
- Run 46725526238 succeeded, GLB candidate artifact 15530505908. Actual generator body heights (excluding hat/hair): Danya 1.53278 m, Tolik 1.55359 m, Roma 1.57758 m, ageYears 12 for all, custom bucket-hat recipe. These are measurements of generated geometry, not a visual or likeness assessment.
- Exporter logs confirm six clips per candidate. Initial seated hip joint heights: Danya 0.48539 m, Tolik 0.44852 m, Roma 0.46036 m; head joint heights: 1.04299, 1.01276, 1.03311 m respectively. These are bone positions, not measured cushion contact; do not blindly use them as runtime seat offsets. The Mustang seat anchors and original assets remain intact.
- Added a separate conversion workflow using the existing Blender exporter (pinned bpy 4.5.3) and OpenUSD 25.11 structural checks: skeleton, animation duration, hat materials, finite joint positions at key clip timestamps. Source is the exact successful GLB run above. Conversion and validation results are pending; no game assets replaced. No photo references provided in this session, so likeness and actual in-car visual validation remain blockers. No Codex used.

## 2026-12-01 — USDZ and candidate integration
- Run 46726404192 succeeded. Artifact 15530012003 includes three candidate USDZ packages and structural reports. Each has 69 joints, a 36.8-second animation timeline, Y-up metre units, and Yellow_bucket_hat / Bucket_hat_crown_seam materials. Facial likeness and visual fit are unverified.
- Added a preview-only calibration step that measures original versus candidate seated hip/head and boarding offsets, preserving the original seat adjustment by joint delta. This is approximate, not proof of cushion/steering-wheel contact. The original USDZ assets and Mustang are unchanged in Git.
- The existing iOS workflow now prepares a temporary candidate bundle from the verified USDZ run, bundles it with optional runtime fit JSON in the CI checkout, and builds a distinguishable 0.6.2 (16) preview. It validates embedded bytes and requires all three candidate rigs in simulator capture receipts. Standard/manual builds without the preview input retain the previous assets. The pinned Actions artifact expires; regenerate candidate USDZ and pass its run ID on manual preview builds as necessary.
- Preview compilation, seating screenshots and phone tests pending. No final publication or photo likeness claim, no Codex used. The verified 0.6.1 IPA remains available separately.

## 2026-12-01 — 0.6.2 preview build and capture fix
- Run 46728401309: candidate calibration, gameplay tests, simulator and iPhone compilation, embedded candidate resource byte comparisons and IPA packaging all succeeded. Unsigned preview 0.6.2 (16) artifact 15531636620 is available at https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/46728401309/artifacts/15531636620 (ZIP wrapper).
- Actual capture logs show Permission denied (shell script executable mode was lost), despite the continue-on-error step being marked successful. No screenshots or pose validation from this run. Restored executable mode, invoked explicitly with bash, made capture mandatory for candidate builds, preserved receipts/screenshots on assertion failures, and delayed the driving receipt until all three rendered rigs are seated. Extended debug-only pose deadline from five to eight simulation seconds. Requested one follow-up verification build via workflow change. No game mechanics or original vehicle/model files changed.
- Next: inspect capture receipts/screenshots; do not claim visual contact or resemblance from structural checks. Device test and actual photo references remain necessary. No Codex used.

## 2026-12-01 — Stage 3 first graphics pass and reporting rule
- Run 46729782233 succeeded, including all five simulator capture receipts (walking, parked, driving, boarding, alighting). Driving receipt verified three candidate rigs and three occupied/rendered seats. IPA artifact 15530794746; gameplay capture artifact 15530524978. Screenshots not visually reviewed here; device testing and photo likeness remain open.
- Added brighter coastal facade palette with existing CC0 texture maps and tinted reflective window materials, Art Deco facade bands/pilasters, subtle palm-bed greenery, a brighter HDR ambient and warmer neutral high sun. No new downloaded assets, no changed collision footprints, no Mustang or character USDZ edits.
- Added near/far building geometry switching at approximately 70/82 m with hysteresis and movement-based refresh, preserving each mission building parent ID and destruction state. Landmarks remain full detail. Both representations remain allocated; measured FPS/memory benefit and visual quality are not yet established.
- Development version 0.6.3 (17), preview candidate build 0.6.3 (18), CI requested. Stage 3 visual review and further improvement pending. All seven stage percentages are approximate equal-weight planning estimates: 90/70/35/0/0/0/0, overall 28%. Codex used 0. Required end-of-task report recorded in AGENTS.md.

## 2026-12-01 — Stage 3 street detail and LOD refinement
- Run 46731547464 had passed Swift tests and simulator compilation at inspection; device compile was underway. No visual screenshot review or device FPS claimed.
- Refined the distant building meshes to match near facade window positions using batched quads rather than full glazing strips; keeps original building positions, size, collision and destruction parent IDs. Added approach stop bars, sidewalk paving edges and symmetric street drains. No new exterior obstacles or vehicle/character asset edits.
- Moved LOD selection to testable CityVisualPolicy: measures distance to building volume, refreshes after vertical or horizontal travel, retains 70/82 m hysteresis, avoids redundant entity writes. Added two unit tests and simulator capture assertions for mutually exclusive near/far groups. New tests not yet run at this checkpoint.
- Development 0.6.4 (19), candidate preview 0.6.4 (20). CI requested. Device visual quality/FPS and photo likeness remain unverified. Planning estimate 90/70/55/0/0/0/0, equal-weight overall 31%. Codex credits 0. Next: verify city build, review captures if accessible, then proceed with remaining city polish or stage 4 if appropriate.

## 2026-12-01 — Stage 3 storefront and greenery pass
- Run 46732132396 completed successfully: full gameplay tests including both new CityVisualPolicy tests, simulator/iPhone compilation, verified IPA (15531619980) and five simulator capture receipts (15533209801). Driving receipt: cityLOD=true, 12 near and 22 far buildings; 3 seated candidate rigs. This confirms runtime switching, not measured phone performance or visual quality.
- Added variable palm height and spread using the existing licensed palm asset, with original curved two-sided ornamental leaf meshes inside the existing beds; batch foliage by three colors. Ground-level windows are wider on three facade styles, with lintel bands; matching distant openings preserve the facade silhouette. Navigation, collision map, destruction parent IDs, character models and Mustang unchanged.
- Added capture receipt for landscaping presence and a mandatory CI assertion. No new external assets; original geometry recorded in ASSETS.md. New changes not yet compiled or visually inspected at checkpoint. Development version 0.6.5 (21), candidate preview 0.6.5 (22), CI requested. Estimate 90/70/70/0/0/0/0, equal-weight overall 33%. Codex credits used 0. Next: verify new build, assess city appearance on device; if acceptable proceed to stage 4 without waiting for photo likeness.

## 2026-12-01 — Stage 4 first vehicle pass
- Stage 3 run 46734460466 had passed gameplay tests and simulator compile; device compile was underway at check. No visual review claimed.
- Replaced the simplest tank/helicopter procedural previews with more detailed original intermediate geometry: animated tread loops, independently turning turret, recoil anchor, cockpit glazing/frame, tail rotor and skid supports. These are not final licensed vehicle models or a detailed visible cockpit interior. Existing Mustang and other vehicle asset files untouched.
- Added render-only track/rotor motion policy, gradual rotor spool, camera-directed tank aim in boss mode using existing shot/damage pipeline, and effects anchored at vehicle positions instead of foot-level. Two pure motion tests, one aim regression test and simulator entity presence assertion added; not yet verified in CI. Flight physics, sound, licensed models and varied weapons still pending. No real-device FPS claim.
- Version 0.6.6 (23) source, candidate preview 0.6.6 (24), CI requested. Planning estimates 90/70/70/25/0/0/0, equal-weight overall 36%. Codex used 0. Next: verify stage 4 tests and model art; improve licensed vehicle assets and flight behavior.
