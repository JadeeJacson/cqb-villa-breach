# Character Tactical Actions P4–P6 — Final Validation (2026-10-21)

Engine: `Godot 4.7.2.stable.official.ed1daf0bf`  
Branch: `feat/character-tactical-p4-20261021`  
Validated head: `61276c28a4b91ea37971eb309dbe22458c62d03c`

## Outcome

P4, P5 and P6 are complete and green in their scoped gates.

| Gate | Checks | Failures | Result |
|---|---:|---:|---:|
| P4 tactical actions | 20 | 0 | PASS |
| P5 death handoff | 14 | 0 | PASS |
| P6 runtime/allocation budget | 1008 | 0 | PASS |
| Character regression | 854 | 0 | PASS |
| P0–P3 polish | 108 | 0 | PASS |
| Legacy verify, repeat 1 | 804 | 0 | PASS |
| Legacy verify, repeat 2 | 804 | 0 | PASS |

The clean project import and all targeted preview/render runs completed with zero script/runtime errors.

## Formal-villa matrix

The complete matrix exercised 626 assertions across 11 suites. Ten suites passed in the matrix. `verify_full_routes` had one nondeterministic player stall at the existing static collider `HallEastB_Collision` on `m1.mission.side_to_bath.forward`; the same unmodified suite then passed independently at 462/0 (`sha256:2ba7ff27ec5c95bd728a7893c37399f59c0a274832c4ef4836a28415e3b31e27`). `play_full_mission` passed 27/0 with all three cycles won in the matrix.

This is retained as a baseline world/navigation flake, not converted to green and not changed inside the P4–P6 character-action scope. See `formal-villa-flake.md`.

## Scope delivered

- **P4:** presentation-only door threshold, supported retreat/yield and pressure reactions; gameplay motor, root motion, door physics, aiming and damage remain authoritative.
- **P5:** one-shot animation-to-physics death handoff with semantic-bone final pose, velocity/context payload and duplicate rejection.
- **P6:** allocation-bounded runtime path and focused budget coverage.
- Enemy, Buddy and Hostage production rigs use the same interruption/recovery contract.
- A front/profile/oblique preview scene and CI runner remain in the branch for reproducible validation.

The PR remains Draft and is not merged.
