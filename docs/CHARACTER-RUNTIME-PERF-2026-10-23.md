# Character runtime performance — WIP

Base: main `5edcd0b4bc5ed749314e109552e0e1b5e893e743`. Preserve the newly integrated production ragdoll path. Dedicated branch; no main merge authorized by this task.

## Stage 1

Added opt-in CPU phase instrumentation (`-- --character-perf`), disabled by default. Animation, upper body, feet, action/head, ports/hitboxes, death capture and attachments/steps are separate. Log every five seconds; these are CPU timings, not GPU time or target-device FPS.

Official Godot 4.7.2 stable installed and SHA512 verified. Private git clone is blocked by missing terminal credentials; this is a source subset obtained via authenticated GitHub MCP, not a full clone. Full production import and gameplay regression NOT run.

Native solver red baseline: 1337 checks, 81 expected performance failures; geometry comparisons pass, 240 full barriers for 80 limb solves. The reference is the unchanged original solver. Test runner instruments explicit barriers only; it does not fake or replace IK results. Raw logs will be archived with the final QA checkpoint.

Run native component test from a complete checkout:

```sh
python tools/run_character_perf_checks.py --godot /path/to/godot --output /path/outside/project/character-perf
```

WIP gates: production compile/import; character gameplay/action/rig/hitbox/death/hostage tests; verify/ops/ui/buddy; real rendering and Windows target-machine A/B. No FPS gain is claimed.

## Stages 2–5 implemented, production validation still blocked

2. Per-instance skeleton index cache, precomputed ready/aim quaternion deltas, cached hitbox/shape references, one-time legacy-eye hiding. Death handoff rotates three preallocated arrays and caches indices, invalidating on skeleton replacement/count change/reset. Immutable imported topology is required while attached; a hot-replaced topology must reset/rebuild the adapter.
3. Shared limb solver snapshots dependency frames (including intermediate roll-joint parents), solves upper/lower/end rotations in memory, then commits once. Non-rigid/scaled chains retain the old solver. Reference mode remains available. Native differential probe: **1337 checks / 0 failures**, **80 vs 240 explicit full barriers** over 80 conformal solves. This is barrier-count evidence, not a measured whole-game speedup.
4. Stable presentation budget waits 0.5s before throttling. Cuffed/tied stable holds evaluate at 4Hz; only stationary offscreen actors beyond 30m use 15Hz. Moving, active aim, recoil/flinch, leaning, turn-in-place, pickup, tactical actions, surrender/cuff/rise transitions remain full-rate. Timelines/cue cooldowns advance on physics ticks. State/root change wakes immediately without charging old idle debt to a new action. Native hitbox commits continue on skipped pose ticks. Newly merged ragdoll branch remains BEFORE budget logic and keeps following physics.
5. Camera/frustum-aware conservative tier, no camera => full-rate; visible and moving actors keep full pose evaluation. Idle-foot ray cache is bounded to 0.10–0.20s, live horizontal BoxShape static supports only, same root and ≤0.1mm X/Z footprint drift. Root/support/shape/resource/disable/layer/TTL changes invalidate it. Foot IK is not replaced by a cached solved pose. Stairs/slopes and moving footprints keep native probes.

Native component suite: **967 checks / 0 failures** (scheduler time/wake, actual physics ground ray/cache invalidation, profiler counters, 300 handoff captures/buffer reuse). Together with the solver suite: 2304 checks / 0 failures at this checkpoint. Full-game production adapter checks are provided but **NOT RUN**; real assets/dependencies are unavailable in this subset workspace.

### Full-checkout validation gates (not yet passed)

```sh
# Run fixed engine import first, preserve its stdout/stderr and reject engine errors.
/path/to/godot --headless --path . --editor --import --quit
/path/to/godot --headless --path . res://tests/character_runtime_perf/production_checks.tscn
```

Then run production character locomotion/hold/actions/restraint/pickup/death/hostage/hitbox suites and verify/ops/ui/buddy via the existing regression runner. Record complete markers/counts and errors; do not substitute the isolated component results for these gates. Real rendered near/far transition, stairs, muzzle/hitscan, surrender/cuff/rescue and newly merged ragdoll checks remain required. No main merge and no Windows/4060/FPS acceptance.

### A/B and rollback

- Optimized: normal project launch. Optional CPU report: `-- --character-perf`.
- Reference comparison: restart process with `-- --character-perf --character-reference`. This restores reference limb barriers and disables sleep/ground cache. It does **not** undo the always-on index/buffer cache; use the base commit for a full before/after comparison.
- Disable only camera LOD: `-- --character-no-lod` (stable bound holds still scheduled).
- Keep same commit/build, seed, actor count, route, resolution and power/GPU settings when isolating a flag. Do not compare cross-map lifetime averages from F3.
- Whole-feature rollback: revert this branch's commits in reverse order or return to base `5edcd0b4...`. No save format, default scene, project settings, AI decision/nav or damage/scoring changes.

Raw red/green/component logs and input hashes: `docs/qa/character-runtime-perf/`. Engine: `4.7.2.stable.official.ed1daf0bf`; official zip SHA512 `9aa00f7a605200940bce3027a567b782f49bd8e940dd06ae9e987bd65aee1b1467edd56ed84fcdcbdd44354bf613bdbb4e5d2913e925850368e150c59ed54c65`.
