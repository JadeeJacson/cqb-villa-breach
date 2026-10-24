# Dagger right thumb — revision 3

Base: wide-combo commit `3ae5b70bf36725a65f37f12f62a2d03e551f457e`, same Draft PR58, unmerged. Runtime delta is confined to three right thumb local rotations in KnifeView. No model/common IK/gun/left-hand/combat/profile changes.

## Pose change
The previous AK `grip_R` thumb plus additive24/32/18° curl raised the proximal joint toward the guard. Knife-only absolute V4 local quaternions now replace those three inherited local rotations after each baked-pose reset. The proximal joint is lowered; distal pad crosses the upper grip diagonally and curls down/inward. No bone origins, rest transforms or scales are edited.

Weapon-local joint2 moved from approximately `(0.024454,0.038137,0.044360)` to `(0.030914,0.006817,0.031046)`; joint3 from `(0.003597,0.004720,0.035346)` to `(-0.009,0.005,0.025)`. Targets describe joints, not the skin surface. Absolute rotations are authored for this V4 rig only; other weapon views are untouched.

## Actual tests
Godot4.7.2 Linux targeted fixture. All exited0, no SCRIPT ERROR / ERROR:
- pose62 / director104 / pistol721 / framing878 / reload4172 / reload-v44172;
- knife60069 / knife-director21 / wide239329;
- new `verify_fps_knife_thumb.gd`: **18524 checks / failed0**, **1089 pose samples** across ready/draw/holster/3combo stages/throw/interact/inspect. Maximum thumb joint drift relative to knife **0.001219mm**, wrist target error **0.000274mm**, no IK failures. Checks cover stable thumb orientation, original segment lengths/positions/scales, normalized rotations, low proximal joint and down/inward20mm distal-axis proxy. Cancellation retains the grip. Most checks are repeated pose invariants, not independent gameplay scenarios.

Existing wide-combo spans, low elbows and contact ticks remain unchanged (`[[1,24],[2,84],[3,152]]`). No damage/range or gameplay changes.

## Visual evidence / reproduction
`tests/capture_knife_thumb.gd` renders3 close-up angles with actual V4 skin and dagger; `CQB_THUMB_CAPTURE_DIR=/absolute/path`, X11 + software Mesa, `--script tests/capture_knife_thumb.gd`. `tests/capture_fps_knife.gd` with `CQB_KNIFE_STILL=1` records the idle FPS frame. Both capture logs have no IK failures. The external before/after image uses identical close-up camera/light settings and matched FPS idle frames; before is the saved base pose, not a different weapon or altered camera.

Run `--headless --path . --script tests/verify_fps_knife_thumb.gd` and original suites. Captures and test fixture use the existing minimal project and imported V4 resources; no fixture project settings, temporary solver probes, generated imports or media are committed.

## Limits
Skeleton joints and a distal-axis proxy are not skinned triangle collision validation. Multi-angle visual review supports the pose adjustment but does not certify no glove/finger/cloth intersection in every gameplay frame. No full-project compilation, real-level Enemy/Hostage gameplay, Windows or target-GPU acceptance claimed.
