# M3 locomotion · production integration

2026-10-20; PR #35. Base main `93aa2da72e1ded5c4fb5de8edb45963ff512adf2`.

## Delivered scope
- Actual Enemy and Buddy use the native 164-bone character through `gameplay_rig.gd`, retaining the HumanoidRig gameplay-port contract.
- Eight-way walk and crouch, forward run, stop/blending, aim/pitch, left/right lean, flinch/recoil; original forward narrow stance (`width_scale=.78`, `knee_out=.02`) retained.
- Read actual owner-local velocity. Animation never writes owner transforms, velocity, AI decisions or navigation. Shared runtime movement library is generated once, not once per NPC.
- Gameplay hitbox ports track the visible skeleton; actual muzzle and support-hand contact; surrender/cuff/rearm state recovery; CPU-skinned dropped rifle with barrel-aligned bounds.
- Enemy/Buddy visual factories and Enemy drop-hook changed. No Player FPS weapon, ammo, damage policy, map, task, AI decision or project setting changes.
- Hold assets are recovered from the existing stage-2 work branch, not imported external commercial models. Main's existing V2/wardrobe assets remain untouched. Older Draft branch ancestry is not merged.

## Acceptance actually run here
Official Godot `4.7.2.stable.official.ed1daf0bf`, Linux.

| Suite | Checks | Failed | Engine errors | Fixture |
|---|---:|---:|---:|---|
| foundation |108|0|0| legacy villa |
| verify |803|0|0| legacy villa |
| ops |230|0|0| legacy villa |
| UI |21|0|0| legacy villa |
| buddy |72|0|0| legacy villa |
| character_gameplay |124|0|0| actual Enemy/Buddy, all 8 walk/crouch bearings, physical floor |

Final affected-suite logs and machine-readable summary are in `acceptance/`. Foundation/ops/buddy each retain one ObjectDB exit warning; no warning suppression. The official headless import completed exit 0 without errors or warnings (`import-final.log`).

`main-smoke-asserted.log` loads the **current furnished main mission**, starts the real Player and autonomous Buddy, checks all 12 enemies have the native rig, drives real Player input, and requires both Player and Buddy to move >.25m. Passed exit 0, no engine errors, with two ObjectDB exit leaks. This is a short startup/follow smoke, not a full mission win or every combat route.

### Test-contract migration (not threshold loosening)
The legacy box-gun FORE_LOCAL test measures a different prop. Native branch now measures actual skeleton-to-prop support and muzzle (<3cm / <1cm), with a deliberate .12m displaced-wrist negative control and recovery. Existing legacy branch remains. Flinch intent is evaluated through rig.update before measuring the resulting chest. Exposed-arm damage probe selects a real lateral arm collision centre instead of a shoulder overlapping the torso; torso-priority and damage rules are unchanged. Verify count increases 802→803. Original CRLF retained.

## Reproduce
From repository root, with official Godot 4.7.2:

```sh
godot --headless --editor --path . --import
python tests/run_regression.py --godot /path/to/godot --suites foundation verify ops ui buddy --legacy-villa --no-import --output /tmp/m3-acceptance
godot --headless --path . res://tests/character_gameplay/verify.tscn
godot --headless --path . res://tests/character_gameplay/main_smoke.tscn
godot --path . res://tests/character_gameplay/preview.tscn
```

Preview uses actual production bodies and collision-resolved controlled inputs; AI is deliberately disabled **only in this preview fixture**. It is labelled accordingly. Main-smoke uses real autonomous AI. Software capture uses `M3_GAME_SOFTWARE_SAFE=1`, Compatibility/llvmpipe, Dummy audio; this only reduces duplicated role-material texture settings, not source assets or project defaults. `preview.html` is a portable embedded actual runtime MP4; open locally. User GIF is exported from the same engine capture, not AI-generated motion.

## Failures retained / limits
- Initial native grip/port/flinch/drop/material-disposal issues and intermediate test syntax/type inference errors were real failures. Final fixes: ordered manual animation/contact/port writers, shared material references during native disposal, explicit Transform3D typing, CPU prop baking and barrel-aligned bounds. Relevant preceding failures are in `failures/`, not erased by final green results. Large logs use contiguous `.partNN.txt` chunks; concatenate in numeric order to restore the complete raw log. No user profiles or binary prop caches are committed.
- An unflagged legacy regression against the furnished villa is **not green**: unmodified baseline verify615/40, ops2/2, buddy72/3; see baseline-furnished. Legacy tests hardcode old geometry/readiness assumptions. This integration does not fix or claim completion of that migration. Both the current furnished-main smoke and legacy-map affected suites are reported separately.
- Full furnished-main **graphical** recording timed out at 300s and 240s under software rendering; the latter reached main ready but produced no accepted final visual sequence. Not delivered as a successful main-scene movie. Current main runtime headless smoke passes; controlled production-body movie is the accepted visual evidence. No Windows/RTX4060 FPS, full mission, real audio, AAA art or whole-game acceptance claim.
- Foot support is a bounded ray/two-bone correction, not arbitrary-terrain foot locking/heel-toe/parkour. Fine garment clipping, native full-body ragdoll, final prop/model art and all LOD/platform performance remain future work. Existing gameplay death root tween remains; this is not a new native ragdoll implementation.
- GitHub check-runs read returns403; commit statuses contain zero checks/pending. Local tests are not platform CI, and branch protections must not be bypassed.

Only this scoped PR should be merged after validation under the producer's explicit authorization; keep older Draft/WIP work unmerged. Main integration is not proof the full game or all M3 art is complete.
