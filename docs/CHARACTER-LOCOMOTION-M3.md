# M3 locomotion — stages 1–2

Player-visible movement takes priority over further garment micro-adjustments.
This is a playable, isolated movement prototype, not a replacement for production
Enemy/Buddy controllers or a completed first-person controller.

## Stage 1 included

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

## Original stage-one boundaries (superseded below)

This first pass is for visual review and rapid iteration. It does not yet include
diagonal blending, crouched strafing/backward motion, terrain/collision-aware foot
placement, camera-relative controls or production controller integration.
Only W currently responds to the crouch toggle. Q/E are stationary lean clips,
not collision-aware cover peeking. The root accelerator is separate from the
authored stride speed; starts/stops may still slide and need in-game feel tuning.
No claim of mocap quality or production combat regression is made.

Initial stage-one smoke check: eight states, 24 sampled poses, finite transforms across all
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

## Stage 2 — reset recovery and eight-way movement

The character-only checkout was restored from PR #33 checkpoint
`9e01b4035a838e264361e500c44afc726648c700`. Godot 4.7.2 and the isolated preview
were rebuilt and the original eight-state smoke test passed before further edits.
This is not a full game restore or a production controller replacement.

### Added

- Four standing diagonal walking clips; speed does not gain a diagonal multiplier.
- Crouched left/right/backward and all four diagonal movements, plus crouch idle.
- Crouched lean left/right, so Q/E do not pop the character upright.
- WASD combinations resolve both axes, rather than W/S taking priority over A/D.
- C now affects every walking direction and idle, not just W. Shift runs only
  straight forward; diagonals use walking speed. Animation rate follows root
  acceleration on starts. Stops/crossfades can still slide: not final foot locking.
- Retained PR #33 forward walking width 0.78 and 2 cm knee guide unchanged.
- Diagonal foot lanes are clamped before leg IK to avoid crossed feet. This is
  a preview safeguard and can introduce brief lateral sliding, not final foot locking.

There are 22 generated states. They are discrete direction clips with crossfades,
not a continuous analogue blend space. Terrain/collision-aware feet, collision-aware
cover peeking, camera-relative controls and production Enemy/Buddy integration
remain out of scope. No full-game regression or final motion-quality claim.

### Recreate the preview after a reset

`tools/create_character_preview.py` creates a copied standalone project from a
checkout, verifies character modules and leaves production autoloads untouched.
Install Godot 4.7.2 and run:

```bash
python tools/create_character_preview.py --output /tmp/m3-preview
godot --headless --path /tmp/m3-preview --editor --import --quit
M3_MOVE_SMOKE=1 godot --headless --path /tmp/m3-preview \
  res://tests/character_locomotion/preview.tscn
M3_MOVE_RECORD=1 M3_MOVE_STAGE=2 godot --path /tmp/m3-preview \
  --write-movie stage2.avi --fixed-fps 24 \
  res://tests/character_locomotion/preview.tscn
```

On a headless Linux host, provide an X server such as Xvfb and Mesa OpenGL for
recording. The copied-project import and smoke check were both rerun successfully.
The default sequence remains stage one; stage two is selected with the above env.

Evidence: `docs/qa/character-locomotion/stage2`. Smoke: 22 states, 66 pose samples,
164 bones, 15 direction/stance input cases and retained width assertion. Maximum
generated leg-target error is about 22 mm at an extremum; this is a prototype
reach limitation, not a millimetre-accurate foot-lock claim.

### Software recording fallback

The normal software-driver captures stopped advancing mid-recording (both
Compatibility and Forward+ attempts are preserved in evidence logs). The final
recording completed with `LP_NUM_THREADS=1 M3_MOVE_SOFTWARE_SAFE=1`, Compatibility
rendering and 12 fps. This capture-only option disables cloth normal maps,
anisotropic filtering and shadows on duplicated studio materials; character
assets, poses, root travel and production materials are unchanged. It is a
workaround, not a proven diagnosis of the underlying driver issue.

```bash
LP_NUM_THREADS=1 M3_MOVE_SOFTWARE_SAFE=1 M3_MOVE_RECORD=1 M3_MOVE_STAGE=2 \
  godot --path /tmp/m3-preview --rendering-method gl_compatibility \
  --write-movie stage2.avi --fixed-fps 12 \
  res://tests/character_locomotion/preview.tscn
```
