# Character actions P4–P6 checkpoint

Branch source is stacked on PR #44. Godot `4.7.2.stable.official.ed1daf0bf` was used for the isolated script fixtures below.

## P4 — tactical expansion

- Added a deterministic, presentation-only action contract for threshold clearance, supported lateral yield and short pressure response.
- The layer never writes the character root, navigation, doors, damage or aim ownership.
- Door/yield actions cannot be stolen by pressure reactions; protected restraint/pickup states cancel the action.
- Shared weapon grip compression drives both arms together; no weapon-only rotation or duplicate prop.
- Production rig exposes explicit begin/cancel calls; no behavior is silently inferred from wall-clock timing.

Isolated final result: `TACTICAL_ACTION 20 checks / 0 failures`, zero parser/runtime warnings.

## P5 — death/physics handoff

- Added a one-shot final-pose bridge for 16 semantic segments.
- Samples final post-locomotion/post-IK bone motion without owning HP, lethality, scoring, weapon drop, corpse or blood.
- Context includes root velocity, complete segment motion, normalized impact, impulse, part/head tag and seed.
- Invalid/duplicate handoffs are rejected transactionally. Character writers are cancelled only after the external presenter acknowledges the matching serial.
- This is the production-side contract for PR #29's presenter; it does not merge the unaccepted ragdoll implementation itself.

Isolated final result: `DEATH_HANDOFF 14 checks / 0 failures`, zero parser/runtime warnings.

## P6 — bounded runtime path

- Tactical pose application no longer allocates a Dictionary every production frame; the dictionary schema remains available for tests/debugging only.
- Continuous death sampling uses fixed 16-element typed arrays. A motion Dictionary is created only for the accepted death context.
- Added counters for captures, contexts and consumption to support profiler/audit integration without changing gameplay.
- Long-loop fixture covers 200 complete tactical actions and 600 full 16-segment captures, duplicate rejection and fixed-array bounds.

Isolated final result: `ACTION_RUNTIME_BUDGET 1008 checks / 0 failures`, zero parser/runtime warnings.

## Acceptance boundary retained

These isolated results prove the new deterministic modules parse and execute on the pinned engine. They do **not** replace the required full private-repository run: existing 854 + 108 character gates, legacy 804 twice, formal villa 11 gates/626 assertions/three mission cycles, real rendered front/profile/oblique media, and target-hardware profiling still need a complete authenticated checkout. Do not merge or call P4–P6 production-accepted until those gates are run on the final branch snapshot.
