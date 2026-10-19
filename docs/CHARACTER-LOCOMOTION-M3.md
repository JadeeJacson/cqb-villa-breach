# M3 locomotion — stage 1

Player-visible movement takes priority over further garment micro-adjustments.
This is a playable, isolated movement prototype, not a replacement for production
Enemy/Buddy controllers or a completed first-person controller.

## Included

- Forward walking and running, left/right strafing, backward walking.
- Forward crouch walking and left/right stationary torso lean.
- Alternating planted/swing foot phases, knee IK, foot lift and recovery,
  pelvis bob/sway and counter-rotation; shared two-hand weapon grip follows torso.
- Real root translation over a grid floor, acceleration/deceleration and animation
  crossfades. Generated clips are played by the existing AnimationPlayer.
- WASD movement, Shift forward run, C crouch toggle, Q/E lean, Escape exit.

## Run

Use the same imported character/hold assets as the preceding hold stage:

```bash
godot --path . res://tests/character_locomotion/preview.tscn
M3_MOVE_SMOKE=1 godot --headless --path . res://tests/character_locomotion/preview.tscn
M3_MOVE_RECORD=1 godot --path . --write-movie stage1.avi --fixed-fps 24 \
  res://tests/character_locomotion/preview.tscn
```

The recording is a deterministic sequence of all eight motions with actual root
movement and a following camera. It is rendered by Godot, not synthesized footage.

## Stage boundaries

This first pass is for visual review and rapid iteration. It does not yet include
diagonal blending, crouched strafing/backward motion, terrain/collision-aware foot
placement, camera-relative controls or production controller integration.
Only W currently responds to the crouch toggle. Q/E are stationary lean clips,
not collision-aware cover peeking. The root accelerator is separate from the
authored stride speed; starts/stops may still slide and need in-game feel tuning.
No claim of mocap quality or production combat regression is made.

Quick smoke check: eight states, 24 sampled poses, finite transforms across all
164 bones. Maximum authoring leg-target error: approximately 6.2 mm.

## Review adjustment — forward walking stance

Forward walking no longer inherits the full wide ready-stance foot separation:
lateral foot offsets use 78% of the original width (about 41 cm → 32 cm total).
Its outward knee-pole offset is reduced from 5 cm to 2 cm per side to bring the
thighs inward as well. Speed, cycle duration, stride travel and all other movement
states are unchanged.

To record just this revised walk:

```bash
M3_MOVE_RECORD=1 M3_MOVE_WALK_ONLY=1 godot --path . --write-movie walk.avi \
  --fixed-fps 24 res://tests/character_locomotion/preview.tscn
```