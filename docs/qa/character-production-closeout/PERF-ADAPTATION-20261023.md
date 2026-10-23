# Character closeout / PR61 adaptation checkpoint

## Scope and provenance

WIP, not final acceptance. Base main e482cf62a4b650019571d5e2a146c75b42ee831c; production baseline d881f8b2261974af5b25af30a98c371d353fe51f. Reuses the existing PR61 (`perf/character-runtime-budget-20261023`, 48da06f98c2b58339a0523c413482e96b2c1ab70), rather than independently replacing it. No changes to default entry, project settings or saves. PR61 remains open; this adaptation does not merge or modify that branch.

Runtime: native dependency-chain IK; cached bone/attachment indices; reusable P5 transform buffers; conservative presentation scheduling; validated static flat-ground probe cache; opt-in CPU stage counters. Kept latest main's spine03 mapping, quaternion angular handoff, 20rad/s cap, death audio, physical gun bake cache, shared corpse registry and authoritative role rules. `--character-reference` is a process-only reference path, not a complete historical-build FPS comparison.

## Fresh evidence (Godot 4.7.2 official ed1daf0bf)

- Restored unmodified main: import exit0, no engine errors/warnings.
- Adapted candidate: import exit0, compile 72/0, no engine errors/warnings.
- Native isolated solver/components passed; raw logs and result hashes accompany this checkpoint. These are not full-game/FPS acceptance.
- First real-rig production fixture: 19811 assertions/0 assertion failures, **FAILED overall** due to SCRIPT ERROR accessing `MOTIONS.idle.cycle`. Its final update supplied speed .5 while the actual CharacterBody velocity was zero. Corrected only fixture input to velocity `(0,0,-.5)`, matching speed; production did not mask the mismatch.
- Corrected real-rig fixture: 19811/0, exit0, no errors/warnings. It uses real assets and adapter on generic CharacterBody fixtures, NOT actual Enemy/Buddy/Hostage scheduling coverage. Actual role matrix is still running at this checkpoint.
- No FPS, Windows/GPU, headphones or actual-player acceptance claim.

## R1 strict physics: hypotheses rejected, source unchanged

Original gates unchanged: five cases, four seconds, 2cm shape penetration, natural stability rather than visual budget freeze. Fresh baseline 389/10; passive drag 1/6 and 2/8 each 389/9; removing external couple 389/9; disabling self-guard 389/10; removing both 389/9. Every run exit1 by assertions, no script/engine errors. All five natural-stability cases remain red. These variants do not solve the mechanism and are NOT adopted. Production ragdoll source remains baseline. Angular restitution already defaults to zero in the exact engine; do not waste a candidate pretending that setting it zero is a fix. Joint-property reflection log retained.

## Next gates / rollback

Actual-role hitscan, surrender/arrest/pickup/rescue/wakeup/death, action timeline regressions; official ops/ui/buddy/blood; controlled death23; formal mission and profiling. Strict physics and target-device acceptance stay independently open. Do not merge this candidate merely because component counts are large. Revert this checkpoint's runtime files to e482cf6 to roll back; tests/tools are additive. Do not revert unrelated main commits.
