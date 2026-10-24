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


## Actual-role and official gate checkpoint

Same runtime source as38b9fc0. The13 actual-role/action scenes all passed with no engine errors/warnings; individual counts/raw logs are in perf-role-matrix/summary.json, not summed as independent features. Actual Enemy/Hostage/Buddy scheduling fixture27/0: offscreen patrol throttle, visible/combat/escort/Buddy full rate, same-tick root/state wake, surrender/drop/cuffs, protected damage/root stability, real rescue, hit collider commits, death ownership.

The new fixture first failed26/2: it incorrectly demanded a cuffed target apply a second damage-pose writer (production intentionally suppresses it), and incorrectly treated Buddy as an Enemy-style Area hitbox actor (Buddy uses the body collider). Its corrected-contract attempt27/1 still replayed stale flinch because its manual tick omitted the production _apply_flinch stage. Final fixture uses actual production flinch-before-rig order every tick,27/0, no errors. These were test-model defects, not hidden production fixes; all attempts retained.

Fresh official gates: ops230/0, ui24/0, buddy72/0, blood67/0, import zero errors/warnings. Default settings/saves restored by official isolated user directories. Controlled death23/full formal mission still in progress here. Additive default120s expiry and full eight-direction motion-equivalence fixtures are prepared, NOT yet passed at this checkpoint. R5a triage separates14 explicit legacy assertion failures plus1 watchdog timeout; it does not turn legacy gate green.

## Additional completed gates / still blocked (02:05 UTC checkpoint)

Runtime source remains38b9fc0. Fresh controlled death23:23 suites/7985 checks/0 failures, no engine errors/warnings. Full formal villa mission: three cycles27/0, exit0, no engine errors/warnings or ragdoll rejection. Default production120s expiry:15/0,7230 actual physics frames, three real roles, only expired retirement reasons, no orphan skins/guns/aftermath/audio references, authoritative mission actors survive. Synthetic native solver benchmark passed but is CPU-only; raw five alternating rounds retained, not a target FPS claim.

New21-case moving equivalence fixture is NOT accepted yet. Initial separated CharacterBody motors at x±3 had tiny different physical floor heights (~0.8mm), amplified by knee IK; both optimized/optimized and reference/reference controls reproduced the same discrepancy. Also replaced a numerically unstable arccos-based quaternion angle measurement with normalized relative-quaternion atan2, without changing tolerances (.1mm/.001rad). A subsequent coincident-motor fixture accidentally commented out add_child and emitted engine errors; it is INVALID, preserved separately, never counted as success. Corrected same-contact fixture is pending. Runtime was not altered to hide these findings.

Independent R3 diagnostic found ~10cm mid-stance forward-diagonal slip on the existing animation, target3cm. This is separate from R2 optimization equivalence. Suspected x-only authoring lane clamp; isolated candidate and sustained16-direction foot/proxy test are prepared, not accepted. No R3 source change in this branch.8/16/24 actual-role same-frame death stress and CPU-stage samples are also prepared, not yet passed.

Actual-engine software-rendered movement preview completed18s/180 frames. The environment emits an unsupported VSync-mode warning; this is not a script error, but the warning is retained. Missing-render-library attempts failed and were rerun only after installing required system libraries. Remaining restraint/turn renders still running. No Windows4060, manual-play, headphone/audio-quality or final visual acceptance claim. PR remains Draft with moving equivalence / burst profiling blockers.


## R2 integration gates completed / independent quality work remains

Corrected same-contact real-role equivalence:63/0 over21 cases/945 frames, no engine errors/warnings; max local position and angular discrepancies both0. Each CharacterBody uses the same real flat-floor contact and ignores the other's layer. Original .1mm/.001rad tolerances unchanged. A/A controls and invalid prior fixture retained. This validates optimization equivalence, not the quality of inherited clips.

Actual-role8/16/24 same-physics-frame death stress: candidate66/0 and reference66/0, no engine errors/warnings. Mixed Enemy/Hostage/Buddy; default corpse12/active-hard12 policy retained; all poses finite, complete kit references cleared and dead authoritative actors continue safely after visual retirement. CPU stage and all30 live-update samples/cohort retained. These are one Linux headless CPU run per path, with stable tied-role scheduling, NOT target-hardware FPS or a statistically controlled speedup claim.

R2's newly added equivalence/burst gates are now cleared. Prior compile72/0, official ops230/ui24/buddy72/blood67 (all0fail), role/action matrix, death23 and full mission remain against identical runtime38b9fc0. Only additive test/measurement fixes followed. No stricter-physics code adopted: contact-triggered native passive drag also389/10 and was rejected/restored.

The movement preview completed; restraint and turn first renders timed out at240 real seconds under software llvmpipe (encoded partial videos are NOT complete acceptance), with only known unsupported VSync warning. Longer-timeout rerenders are in progress, actual screenshots inspected for visible surrender/cuff/hostage-bound states. No Windows/GPU/manual/headphone acceptance.

R3's new sustained16-direction fixture is separately red: baseline48/4, removing diagonal x-clamp48/2. Forward-diagonal drift falls from~10cm to<=1.4mm without proxy collision there; two inherited pure-strafe foot-proxy overlaps remain. These are NOT caused by R2 runtime optimization and are not declared fixed. R3 candidate is isolated, not part of PR65. Strict389/10, legacy786/15 and target-device acceptance remain explicitly open.
