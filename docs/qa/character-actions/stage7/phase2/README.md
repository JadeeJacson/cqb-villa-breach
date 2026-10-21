> Historical checkpoint. Current handoff and unresolved acceptance gate: [STATUS.md](../STATUS.md).

# Phase 2 — physical betrayal pickup (source checkpoint)

## Implemented
Observe rifle → supported unbound rise → actual navigation/move_and_slide → stop
and face → single-knee hip hinge → reach the actual ground prop → grip → lift /
continuous regrip → left support hand → supported stand → ready → combat.

The dropped CPU-skinned rifle records its real wrist frame. A claim prevents
multiple pickups; the existing rigid body is the sole visible gun until final
handoff. Wrist clearance follows actual ground, never rays through the floor.
Grab preserves the exact world transform. A bounded airborne regrip restores
native offset before handoff. No root teleport, duplicate gun or instant rearm.

Remain surrender-protected/cuffable throughout the action. Missing/moved props,
lost claim, blocked/unreachable paths, timeout, arrest, damage, death and external
state changes cancel it. Post-grab interruption releases the SAME rigid body;
combat aim/shooting gate stays disabled until complete. Restore normal nav and
collision settings. Pause only cosmetic 9s expiry of surrender rifles, preserving
both settle timers, damping and floor physics. Owner teardown releases resources.

## Results at checkpoint
- Existing final native-character gates: **631/0**, original thresholds.
- New physical pickup gates: **45/0**, actual Enemy, actual floor/nav/body,
  before/after-contact interrupts, blocked wall, unreachable route and unique prop.
- Real randomized toss/settle/approach/pickup headless sample completes combat;
  previously exposed and fixed a nav stop-distance dead band and below-floor
  wrist pivot. Red attempt diagnostics remain outside final pass logs.
- Foundation scoring now waits for actual pickup; never forces instant combat.
  Original ROE/execution assertions retained; one new early-rebel rejection.
- Final default 18-suite full-project regression is queued/running serialized.
  This source checkpoint is NOT final whole-project or human feel acceptance.
- Known pickup-fixture exit warning: 2 ObjectDB instances. Not zero-warning.

Reproduce with `python tests/run_character_pickup.py --godot /path/to/godot
--output /absolute/empty/outside/project`. Also use the full regression runner.
Controlled visual recording and final full-project reports follow separately.
PR stays Draft; no merge.
