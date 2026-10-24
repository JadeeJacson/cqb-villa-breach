# P5 physical-profile bone coverage

Status: scoped production fix; not complete D0 angular handoff.

The capture list contained spine02 while ragdoll_v2.json maps abdomen to spine03. GameplayRig maps the configured physical bones, so abdomen previously used the root-velocity fallback. Replace the unused capture entry with spine03, retaining 16 entries and the existing API.

The strengthened test checks exact configured-bone coverage and samples a real Skeleton3D abdomen displacement of 0.02m over 0.01s. Native Skeleton caches are initialized before both samples. Identical valid fixture: old production source 18 checks / 4 failures; fixed source 18 / 0. No tolerances were relaxed.

Godot 4.7.2 final validation: import clean; compile 72/0; P6 runtime budget 1008/0 (SceneTree invoked with --script); production presenter 29/0; production contact audio 57/0; real surrender hitscan 180/0. Evidence is stored beside this report.

Earlier fixture attempts without initialized Skeleton caches and an incorrect P6 .tscn invocation were invalid and are not counted as passing evidence. The valid red/green pair and correctly invoked P6 log are explicitly named.

Boundary: this fixes linear abdomen motion coverage only. Angular initial velocities remain unimplemented. Full formal mission navigation, strict natural settling, legacy verification and Windows/GPU performance remain separate open work.
