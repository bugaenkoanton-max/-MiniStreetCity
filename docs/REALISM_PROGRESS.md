# Mini Street City — checkpoint
Updated: 2026-12-01

Documentation modularized; no gameplay code changed in this task. Existing Mustang visual progress was reported by the user; no fresh device verification in this task.

| Stage | Status |
|---|---|
| 1 | In progress — mission core and opt-in GameState/weapon integration committed; scene/HUD pending |
| 2 | Pending; user will supply photos |
| 3 | Pending |
| 4 | Pending; preserve existing Mustang |
| 5 | Pending |
| 6 | Pending |
| 7 | Pending |

Next: implement the visible boss and building/HUD presentation, then enable the new mode in the app and validate integration. Do not rewrite the existing BossMission core or GameState integration unless a concrete test failure requires a fix. After each work session append actual changes, commit IDs, tests/build results, blockers and the next concrete action. Never mark untested work complete.

## 2026-12-01 — Stage 1 checkpoint (ChatGPT)
- Inspected GameState, CityLayout, CityScene, CityArt, CityExtras, CityHUD, GameViewController, existing tests, and iOS workflow. Existing release remains 0.6.0 (14). Existing enemies are robot/drone-like figures; the old wandering rex is rendered separately.
- Added GameCore/BossMission.swift (1beb1dc1f1f8627e8e52200dd1de0aa714cee39b): configurable 600-second timer, boss HP, building HP, sequential targets and tail/fire/shove attacks, health-based attack tempo, city survival, win/loss, reward. A 100-HP building takes ten standard hits. Timeout defeat remains configurable, not separately approved by user. Reward and weapon damage values are provisional balancing choices.
- Added five pure Swift tests (35e59cb4363fcfdcbc7ad259cbc2dc8a6facf0fe). All five passed locally in an isolated Linux Swift package using the same mission source and tests (module name adapted); no full repository or iOS tests run.
- Opt-in GameState(bossMissionEnabled: true) integration (f8db32e1907041345a4cde4c7711b04ac543b1f2): removes legacy enemy spawns in this mode, advances mission clock, uses existing fire input and weapon purchase upgrade, supports tank/helicopter firing and rewards. Added two integration tests (c4c6fab887a8d8b8b4a3e642e05c5736353b44), not yet executed. Existing GameState() default and actual app behavior remain unchanged so the current playable release is not broken by an invisible boss.
- Remaining: visually replace old rex with legal boss model or explicitly temporary original proxy, implement pursuit and attack cues, associate independently renderable buildings (CityArt currently batches building geometry; landmark entities need handling), synchronize damage/collapse and collision geometry, HUD countdown/boss health/city percentage/outcome, helicopter fire button, enable boss mode in GameViewController including restart; check mission balance, run full Swift tests and iOS CI. Existing iOS workflow's push filters do not include this branch; manual dispatch or a narrowly scoped CI change is needed. No new IPA, no device FPS verification.
- Do not redo completed core work. Begin with scene/HUD integration and tests; preserve Mustang and character assets.
