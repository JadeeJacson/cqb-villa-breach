# Dagger wide motion / inward idle — revision 2

Scope: `fps_knife_view.gd` presentation only; original glTF, combat profile, damage resolver, Player/Manager, common V4 IK and all gun presentation sources unchanged. Based on dagger `c389131`; PR branch normally synchronized to main `e56caa1` with merge `c95f288`. Draft PR58 remains unmerged.

## Actual results
- Godot4.7.2 targeted fixture: pose62, director104, pistol721, framing878, reload4172, reload-v44172, knife60069, knife-director21: all failed0, exit0, no SCRIPT ERROR / ERROR.
- New `tests/verify_fps_knife_wide.gd`: **239329 checks, failed0**. 241 progress samples ×3 stages, plus inspect/interact/throw/idle samples. Most checks repeat unchanged bone origins/scales, not independent gameplay scenarios.
- Dense attack wrist target maximum error **0.000274 mm**; no IK failure, both elbows below wrists at all sampled attack poses. No bone-length/origin/scale edits and no relaxed solver thresholds.
- Slash hilt span: **0.45498 / 0.49994 m**, left then right. Thrust travel: **0.294996 m**. Root shoulder lean <0.16 m, reset at idle/cancel. Idle blade +Y points inward/left; outward +Z broad face points toward camera. All keys meet idle continuously.
- Existing FSM contact ticks unchanged: `[[1,24],[2,84],[3,152]]`, tested at4/15/30/60/144/240fps. Damage38/42/65, reach1.65m and one contact per stage unchanged.
- Production source wiring contracts15 passed; **source assertions only**, not runtime acceptance.
- `tests/capture_fps_knife.gd`: actual Director/FSM/V4 capture, 330 frames, all3 stages/markers/backend callbacks, gun→knife switch, inspect, locomotion, interact, death/cancel. Original simulation60Hz; capture every2 steps (30fps). User preview encoded15fps = **2×slow**, 22s. No old footage reused. `CQB_KNIFE_SLOW=1` controls capture stride, not combat clock.

## Reproduce
Godot `--headless --path . --script tests/verify_fps_knife_wide.gd` and original eight suites. Software capture: set `CQB_KNIFE_CAPTURE_DIR`, optionally `CQB_KNIFE_SLOW=1`, run `--display-driver x11 --audio-driver Dummy --script tests/capture_fps_knife.gd`. Encode matching capture cadence for normal speed, half cadence for slow inspection.

## Limits
Linux llvmpipe / minimal targeted project fixture. Actual Director/FSM + imported V4 hands, fake inventory/player/contact backend. Separate real Godot physics tests cover resolver walls/range/token. **No full project build, live Enemy/Hostage gameplay, Windows, target GPU or frame-rate acceptance claimed.** Wrist/continuity checks do not prove finger/cloth skin clearance; those still need in-game artistic review. Rendered swing arc is visual; unchanged center-forward hit fan does not sweep the full visual arc.
