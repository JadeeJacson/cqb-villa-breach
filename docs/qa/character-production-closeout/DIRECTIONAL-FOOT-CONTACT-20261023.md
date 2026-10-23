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
