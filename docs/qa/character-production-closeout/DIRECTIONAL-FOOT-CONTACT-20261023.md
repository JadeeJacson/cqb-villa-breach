# R3 directional feet / isolated candidate

WIP on main5879a225 (#65); not final acceptance. No default entry/settings/save changes. Only procedural clip authoring changes, not body velocity, AI, global physics or gates.

## New sustained actual-role gate

`tests/character_gameplay/directional_foot_quality.tscn`: actual Enemy, motor-resolved flat-floor motion,16 standing/crouched directions,180 frames each (first30 excluded for blend-in). Original target from R2 diagnostic: <=3cm horizontal mid-stance world foot drift. Added independent clearance target: existing ragdoll_v2 foot capsules (.045m radius, .15m tip) overlap <=5mm. Uses actual skinned foot transforms, not just x-lane signs; finite poses and support grip <=6mm. Not stair/turn/manual visual acceptance.

Baseline current-main runtime:48 checks/4 failures. Two forward-diagonal slide failures (~.103/.101m) and two standing strafe foot-proxy overlaps (~.083m); crouched directions clear. Source/input/gates unchanged between baseline and candidate.

Diagonal-only candidate: removing the x-only lane clamp gives48/2. Forward-diagonal drift <=.0014m and foot-proxy gaps>.13m; backward-diagonal slip also drops. Two pure-strafe overlap failures remain unchanged, so not called complete. The removed clamp pinned a planted foot in body-local x while the body moved diagonally; it was not a real world-space foot lock.

## Current unaccepted lateral repair

For pure lateral clips, minimum neutral ankle span = half-cycle lateral travel + existing .09m foot-proxy diameter + .02m clearance. Widen only this authored clip if needed, symmetrically; do not clamp the in-stance trajectory or slow body/world motion. Crouched clips already wider than this minimum remain unchanged. This addresses double-support following-foot overlap; cadence, lift, source rig and other clip widths unchanged.

**Merge blockers**: current lateral-span candidate not yet run; compile; impacted locomotion/turn/pose/actions/P5 death regressions; actual-engine forward-diagonal and lateral visuals. Keep Draft until these pass, retain failed attempts. Strict physics389/10, legacy786/15 and Windows/GPU/manual/headphone acceptance remain separate open work, not resolved by this change.

Rollback: restore only scripts/characters/locomotion/locomotion_study.gd from main5879a225; tests/docs additive.


## Candidate integration results

Lateral-span repair first passes48/0, no engine errors/warnings. To exclude visually crossed x-lanes hiding actual leg penetration, extended the same sustained test with all9 opposite thigh/shin/foot capsule pairs using exact existing ragdoll profile offsets/radii and its <1cm leg-start safety standard. Baseline64/6 (previous4 plus two lateral leg-overlap failures); candidate64/0 over16 directions/2880 physics frames, no engine errors/warnings. Gates remain unchanged between baseline/candidate. Earlier48-check fixture/source preserved with failures.

Compile72/0 and clean import.15 impacted actual-role/action scenes all pass, including production presenter29, audio57, angular handoff22, surrender hitscan180, restraint36, pickup47, stage6feedback212, propbake52, gameplay124, refinement87, timeline37, lean50, pose68, turn48 and initial foot-quality48. Individual raw logs retained; counts are per-test assertions, not independent feature totals.

Focused actual-engine Buddy/Enemy side-step and forward-diagonal recording completed4 states/72 frames with LP_NUM_THREADS=1 under software Mesa llvmpipe. Screenshots inspected for both side-step clearance and diagonal posture. The warning about unsupported VSync is retained, not hidden; no script/engine errors. Authoring maximum leg target error increased from~2.2cm to~3.2cm on the shared generated library; runtime planted-foot/grip/proxy gates above remain passed. This is incremental clip-quality acceptance, not perfect art, stairs, fullmanual play or target GPU certification.

R2 restraint longer-timeout recording completed145 frames; turn software rerender almost stalled around frames77–79 and was manually terminated, not called complete. Headless standing/crouched30/60/120Hz turn48/0 remains independent. Prior invalid renders/timeouts preserved.

Formal villa three-cycle replay is still running at this document-generation point; completion will be appended before merge. Strict natural physics389/10 and external Windows/GPU/manual/headphone work remain open. No R1 parameter experiment is included.


Final formal mission: all three cycles won,27/0, exit0, no engine errors/warnings or ragdoll setup rejection. Final cycle1 arrest/8 kills/9 doors/3 evidence, no hidden horizontal teleport. Integration blockers above are cleared; remaining strict/device/art boundaries stay explicit.
