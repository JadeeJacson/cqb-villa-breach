# Character polish P0–P3 — execution checkpoint

Base main: eb0cceb183c893f64cdd26bc71e7f2e0ccc4013c. Branch: feat/character-polish-p0-p3-20261021.
Godot official 4.7.2 stable; Linux offline/GL software rendering is not target-Windows performance.
No stage is complete merely because it was requested. Each stage needs fresh raw evidence.

## Frozen scope / gates
- P0: establish a minimal failing real hitscan/animated-hitbox regression, fix actual same-frame synchronization if reproduced; inspect original platform fixture action-state reuse; run main legacy verify repeatedly with full coverage and unchanged damage/ROE thresholds. Identify native audio exit leaks and use the existing measured playback-drain contract rather than sleeps/suppressed warnings. Full affected main verify/Ops/UI/Buddy/intimidation plus compile and foundation at final freeze.
- P1: distribute pickup bend/weight across hip/knees/spine, stage gaze/torso/empty-hand approach and lift, preserve gun contact and planted support; smooth ordinary locomotion/aim/crouch transitions and preserve the accepted larger-step turn. Record matched before/after front, profile and oblique continuous samples. Artistic quality is subject to review, not inferred from numeric checks.
- P2: explicit accessible grip and approach validation; real floor slopes/steps, eight landing orientations, both sides/near walls, moved/unsupported/inaccessible props and path failure. Real capsule navigation/motor; either contact original gun continuously or reject safely. No world/root teleport, stretched bones, duplicate gun or early fire. Geometric/hand/foot orientation and interruption checks, not wrist distance alone.
- P3: same transition contract across Enemy/Buddy/Hostage and formal subclasses, rapid movement/aim/crouch/lean changes; surrender/cuff/bound rise/pickup interrupt/cancel/reentry. No competing skeleton writer, gun/protection mismatch or leaked claim. Formal furnished-villa full 11-gate run and three actual mission cycles after source freeze.

## Delivery per stage
Small recoverable source/test commits, raw red+green logs, exact source fingerprints, actionable resume point, actual engine media/restoration payload. Final run uses new external output folders and isolated profiles; errors/warnings/coverage/exit markers are checked. No unrelated PR29/38/39 work or map geometry changes. No automatic merge of this new polish branch.

## Initial observations (not fixes)
- Existing latest main verify 804/3: aim torso, IR40 event and AR control all miss. Earlier 737/3 arrest timeout is not root-caused; preserve both.
- Existing native ports are moved after animation but no explicit CollisionObject3D transform flush occurs before same-tick hitscan; minimal reproduction will decide, not assume.
- Verbose baseline real-toss exit: one AudioStreamWAV and one AudioStreamPlaybackWAV (refcount1) leak. AudioManager already has weak playback tracking and bounded drain; several tests call SceneTree.quit directly. Baseline verbose log stored outside project pending archive.

Status: P0 in progress; P1/P2/P3 planned, not accepted.
