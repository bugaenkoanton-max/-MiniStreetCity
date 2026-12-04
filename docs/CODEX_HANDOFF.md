# Codex handoff — readiness gate and bounded tasks

Current native Swift/RealityKit branch: realitykit-realism-0.6.0. Do not rewrite the engine or start a new project. See AGENTS.md and REALISM_PROGRESS.md.

## Active checkpoint

Current art source is `236086f`, version 0.8.17 (78). The three portraits, shirt contours, glasses, backpacks and sling strap have been revised after the owner's rejection of build 77. Inspect the new models at face and full-body scale before accepting likeness. The local resource-only IPA reuses the verified build 77 executable. All 81 Linux tests and three offline USDZ checks passed. The [build 78 job](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/47289452937) never acquired a runner due to the GitHub billing gate. The last successful simulator baseline is the [build 77 iOS run](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/47120780627). Next integration step is one iOS run with the revised characters, followed by inspection of clothing and straps at the car seats. Keep private references outside the repository.

## When to transfer

Continue inexpensive ordinary ChatGPT work on repository code, targeted tests and CI diagnostics while it produces concrete verified improvements. Do not transfer simply because an approximate stage percentage is high. Transfer when:
- Cumulative core tests and mandatory simulator scenarios pass, including vehicle damage, destruction, seating and restart-related regressions; or a named binary/RealityKit tooling blocker remains after two focused attempts.
- A verified unsigned IPA is available; actual iPhone testing/signing must be done on the user's device.
- The remaining work primarily needs local 3D inspection/editing, rigging, visual iterations or device profiling rather than text-only code changes.

This is a handoff gate. Release acceptance still requires the checks in CODEX_ACCEPTANCE.md.

## Prioritized Codex task packets (one task per session)

1. **Character asset realism (stage 2).** User provides private photos directly in that session; never commit or publish reference photos. Three age-12 characters, heights 150–160 cm, yellow bucket hats, Danya slim, Tolik sturdy, Roma fuller. Improve face likeness, clothing and natural movement; keep Mustang driver/front/rear seating and six clips. Use local render and in-car screenshots, compare against current assets, verify no regressions. Do not touch city/vehicle logic.
2. **Vehicle asset art (stage 4).** Replace provisional vehicles with licensed, redistributable assets. Preserve red Mustang USDZ and existing seats/wheels/doors. Independently articulated turret/tracks and rotors, correct scale/orientation, optimized textures and geometry, collision alignment, offline packaging. Check source/author/license in ASSETS.md before importing. If inaccessible, identify exact blocker, not fake downloads. Existing game weapon mechanics remain authoritative.
3. **Boss art (stage 6).** Original legally usable cinematic giant with textured skin, rigged limbs/tail/jaw, heavy gait, telegraphs, breath, defeat and non-graphic attack presentation. Integrate existing mission state without altering ten-hit buildings, reward or time rules. Verify close-ups and city collapse, compare original preview.
4. **Device profiling and release (stage 7).** Profile real target iPhone, measure callback FPS separately from presented frame/GPU timing, use Instruments where available. Optimize the measured bottleneck, not unmeasured assumptions. Verify actual gameplay, audio, repeat restart, mission outcomes, AltStore signing on user device. No final tag before acceptance.

Read only the relevant stage specification plus current checkpoint. Default one agent; up to three independent agents only if needed and file ownership is disjoint. Do not reread all files, regenerate stable assets, or run repeated full CI for minor edits. Each task ends with diff/commit, relevant tests, actual visual evidence if available, blockers, next task and all seven stage percentages. No credit consumption by Codex in the ordinary ChatGPT session.

## Evidence from actual visual review
Read [REALISM_VISUAL_REVIEW.md](REALISM_VISUAL_REVIEW.md) for the seven simulator frames from 0.7.5. The Mustang is visibly green, not red; correct only its verified paint slots without replacing its geometry. City lighting/facades and the original kaiju remain noticeably simplified. Prioritize these concrete defects over further arbitrary procedural detail. The specialist art handoff is justified by this evidence once current integration verification is resolved.

### Baseline gate reached; specialist art is appropriate now
0.7.6 (44) passed 59 tests and all eight simulator checks, including Mustang material resolution and full building collapse. Ordinary ChatGPT may continue independent fixes requested by the user, but do not use more procedural placeholder passes for the final monster. The red paint runtime correction is in 0.7.7 pending CI and image review. Keep unsigned 0.7.6 as the verified fallback.

### Updated evidence and fallback — 0.8.0 (52)
Second visual audit in REALISM_VISUAL_REVIEW.md confirms red Mustang and blue sky in actual screenshots. Preserve those corrections and working seating. The main remaining visual bottlenecks are the original toy-like monster, generic character faces/contact animations, sparse repeated facades, primitive vehicles and destruction effects. The fully verified fallback is now [0.8.0 unsigned IPA artifact](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/46749203770/artifacts/15542009945), with [actual frames](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/46749203770/artifacts/15542855080). Current 0.8.3 includes verified targeted mission tests but release repair is queued; do not treat it as verified. Specialist art work can proceed independently from verified baseline in a separate branch, without changing gameplay. Prefer boss art first given user's explicit dissatisfaction. No claim that Codex alone guarantees high-quality assets.

### Earlier verified technical baseline: 0.8.3 (58)
[Verified unsigned IPA](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/46751193180/artifacts/15543500820) and [eight simulator captures](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/46751193180/artifacts/15543661309). 73 tests and all eight scenarios passed, optimized iPhone compiler failure repaired. New weapon balance passed 24 targeted Debug/Release tests; 0.8.4 includes it and facade texture restoration/resource caching, pending full validation. Do not treat latest unverified source as a verified IPA. Scene setup 3.3–6.2 s in simulator with city and companions prominent; measure on device before choosing asset-decoding/GPU optimizations. Preserve all existing test gates. Specialist tasks remain boss first, then characters, vehicles, environment, device profiling.

## Current specialist acceptance checklist
Use [CODEX_ACCEPTANCE.md](CODEX_ACCEPTANCE.md) as the bounded task/acceptance specification. Use the verified build 77 checks as the baseline for the next character task.

## Stage 6 integration boundary
The verified 0.8.4 revision is `1993f619a4042eae7dac8a8b4847efc66152fb58`. It passed core tests, simulator and optimized iPhone compilation, unsigned IPA validation (artifact 15545455384) and all eight capture gates (job 143023478339). Preserve the current working branch, engine, offline bundle and red Mustang.

Read AGENTS.md, the stage 6 specification and section A of CODEX_ACCEPTANCE.md. The presentation path is `BossRig.swift`, `CityScene.swift` and `BossVisualMotion.swift`. Keep `BossMission.swift` and `GameState.swift` authoritative for gameplay. Offline validation requires all eight scute groups to bind the same unique dorsal material. Runtime checks the imported joints and dorsal material slots on the skinned mesh. The open-jaw bind pose uses a closing offset at idle and relaxes toward the bind angle when firing. Review feet, scale, dynamic poses, mouth origin, all attacks, defeat and boss framing in actual gameplay. Preserve the existing checks and wait for release acceptance before tagging.
