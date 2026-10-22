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
