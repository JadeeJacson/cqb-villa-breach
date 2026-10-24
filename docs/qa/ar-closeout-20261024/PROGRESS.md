# AR #57 recovery checkpoint

- Base main 3edf45df0b616841f4de46bac3bd348ce56fda8f merged normally into original PR branch.
- Blender 4.5.4 regenerated original 184 meshes / 28,494 tris with correctly rebased bolt, charging-handle and selector pivots; rest geometry unchanged. AK authoring function and package_modules.py remain byte-identical to main.
- Godot 4.7.2 native import and independent AR asset tests executed in a dependency-closure project, NOT the complete game.
- Remaining work: finish isolated AR FPS calibration, action/optic suites, rendered inspection and integration disclosures. Do not call the entire game validated.

Validation attempts: asset test initially had an inferred-type parse error, corrected explicitly. A later atomic-swap failure revealed the FPS fixture had a stale loader (764ba173); resynchronized to current main loader blob 64c100cb, then all 364 checks passed. No production-loader change or weakened assertion.
