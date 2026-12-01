# Visual audit — 0.7.5 (42), 2026-12-02

Evidence: actual simulator captures, not generated mockups.
[Capture archive](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/46744701817/artifacts/15540322292).
Reviewed walking, parked, driving, boarding, alighting, damage, boss images. Original 2622×1206 frames. Capture run failed the Mustang damage assertion; other six scenarios reached their expected receipts.

## Findings and acceptance tasks

- Mustang: good recognizable body, working door and wheel geometry. However, **its visible paint is green**, not the requested red. Preserve the existing USDZ geometry, original rig, seating and door motion; restore red paint using verified paint material slots only, and verify a parked screenshot. The red car also visible in some frames is a different vehicle. Do not recolor tires, trim or interior.
- Characters: yellow hats, body proportions and three seats are visible. Face likeness cannot be assessed at this distance; some seating/boarding contact looks awkward. Need close-ups and side views, private photo inputs from user in Codex, actual seat/steering-wheel contact and natural motion. Do not claim resemblance.
- City: visible textured asphalt, regular buildings and streets; lighting is gray/cloudy rather than bright sunny coastal, repeated boxy facades, sparse street detail and flat grassy areas. Target more natural facade variation, greenery, street furnishings and sunny lighting while preserving layout and destruction IDs. Do not rewrite city mechanics.
- Boss: recognizable original giant with joints and dorsal features, but silhouette is toy-like, limbs and belly visibly assembled from simple forms; lacks coherent textured skin. Boss capture contains distracting foreground geometry/occlusion at edges. Need a properly textured original rigged monster, more natural proportions, unobstructed debug camera and close-up motion verification.
- Damage: capture explicitly failed (damageParts=0); Mustang appeared pristine. Corrected 0.7.6 hierarchy matcher is pending simulator confirmation. Do not label damage fixed yet.
- HUD shows momentary simulator callback values from 1 FPS in the early walking image to 58 in boarding/damage. These are not sustained benchmarks or device GPU/display measurements.

## Technical status

Full-mission targeted CI run 46746032474 passed all 10 tests, zero failures, including both new long-run scenarios. Corrected 0.7.6 run 46745482556 passed gameplay tests, both iOS compilations and verified IPA packaging/upload at inspection; captures still pending. [IPA archive](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/46745482556/artifacts/15542005489) is unsigned and not yet fully capture-verified.

## Handoff decision

Specialist visual work is now the major quality bottleneck, as directly demonstrated by screenshots. Ordinary ChatGPT should finish the current validation and record any remaining binary/runtime blocker; do not spend repeated sessions creating more procedural placeholder geometry. Then transfer individual art tasks to Codex (see CODEX_HANDOFF.md), with actual before/after capture evidence. Codex does not itself guarantee cinematic quality or on-device access; user must provide photos and test on their iPhone. Do not publish a final release until acceptance.

## Second actual visual audit — 0.8.0 (52)
[Eight simulator frames](https://github.com/bugaenkoanton-max/-MiniStreetCity/actions/runs/46749203770/artifacts/15542855080). Downloaded and inspected all eight. This supersedes the corresponding 0.7.5 findings, not the outstanding artistic acceptance requirements.

- **Mustang color visually verified:** red body across parked, boarding, alighting and driving. Three paint components recolored; wheels/trim/interior retained. Damaged frame has visibly dark headlamps and altered glass compared to parked frame. Do not regenerate this model. Dents/scratches still insufficient.
- **Sunny presentation visually verified:** clear blue background and warmer/brighter facade colors; road texture remains visible. The city is still schematic: flat grass, repetitive rectangular buildings, sparse palms, limited facade/roof variation and mostly empty sidewalks. Uniform sky, not photographic clouds. Need asset-led improvements rather than arbitrary palette changes.
- **Characters:** three yellow hats and all occupied seats shown. Boarding/alighting still needs hand/foot contact checks and closer views. The driver appears upright; facial likeness cannot be established. No private photos used in this candidate.
- **Boss:** boss frame is partly obscured by its target building despite improved camera selection; collapse frame shows its toy-like head, bulbous limbs, simple segmented tail, rounded smoke spheres. Replace provisional mesh and improve effects in specialist task. Do not infer finished destruction animation from one still. Collapse receipt independently confirms collision removal and visible rubble.
- **Performance:** short callback measurements show startup maxima 1.0–3.65 s; post-startup means 4.1–40 FPS depending on fixture; HUD snapshots 3–60 FPS. No physical iPhone FPS or startup improvement established. Latest scene-construction instrumentation in 0.8.3 pending.

Visual correction of Mustang and clear sky accepted at this intermediate checkpoint. Final GTA-like visual quality is not accepted. 0.8.0 is the fully verified unsigned fallback; 0.8.3 release compiler repair is queued.

## 0.8.3 actual visual checkpoint
Inspected eight actual frames in artifact 15543661309. Red Mustang, blue sky and three seated characters persist. Boss close-up in collapse frame still has bulbous muzzle/limbs and simple triangular dorsal plates; building partly obscures boss frame. Facades flat and repeated. This confirms the specialist priorities. No claim that 0.8.4 textures have been visually verified.
