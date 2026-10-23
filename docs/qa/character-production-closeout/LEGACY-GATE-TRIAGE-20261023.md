# R5a: legacy verify failure triage (not a green certificate)

Evidence examined: prior main-d881 full-resource `legacy-verify-second/verify.log`, checks786, failed15, exit15, SCRIPT ERROR1. These are historical results, not a rerun on PR65. The count comprises fourteen explicit `[FAIL]` assertions plus the harness's own `[TEST] TIMEOUT` at step15 (`DEPOT_WAIT`), not fifteen unexplained physics regressions.

| Failure(s) | Current implementation / cause evidence | Disposition |
|---|---|---|
| narrow VM FOV (75 vs75) | `fps_director.gd:VIEW_FOV=75` explicitly calibrated V4 arms; `_enter()` overrides legacy50 | Legacy50 contract mismatch for managed FPS. Must branch assertion on actual director ownership, not change production FOV to satisfy old assertion. |
| postfx layer compares VM11 with HUD10 | `_top_canvas_layer` recursively takes maximum CanvasLayer; new FPS hit marker layer11 is above HUD by design; actual ViewModel canvas remains5 | Harness selects the hit marker, not VM compositor. Verify specific VM TextureRect CanvasLayer. |
| ADS center HUD dot hidden | FpsDirector `_process` explicitly hides legacy `_ch_dot/_ch_glow`, replaced by actual optic | Managed-FPS contract mismatch. Check actual optical projection/visibility, not force redundant HUD reticle on. |
| VM camera delta .0693m/.0113 | legacy camera copies transform in `_process`; test reads in another live update; current FPS camera/view pose may advance separately | Not yet proven harmless or superseded. Need correct post-update observation and visible projection test; keep unresolved. |
| muzzle-to-primitive barrel .460m | `_check_optic` infers forward tip from legacy BoxMesh nodes; director hides old weapon and reparents authoritative muzzle into new view | Measurement targets wrong geometry under managed FPS; verify current WPN muzzle transform and ray direction. Still requires new executed gate. |
| reload muzzle dip0px | test manually advances Weapon.update; managed FPS animation driven by director state/pipeline | Wrong animation owner under managed FPS. Need current director/hand/reload test, not lower required dip. |
| Buddy breach2 + crack/flash3 + frag3 failures | `command_*` rejects only invalid door, no ammo or dead/downed Buddy; source has no new LOD gate and Buddy is always fullrate. Fixture selects first existing live-world Buddy without asserting/restoring viability | Likely invalid actor prerequisite, but log lacks flags so NOT classified as proven stale. Need diagnostic `is_dead/is_downed/hp/cmd reason` at exact entry. No production bypass of dead/downed checks. |
| timeout step15 | Global180s timer increments errors and invokes `_finish` while switching scenes; late checks read freed `_main` in `_check_perf_probe` | Real test lifecycle defect, not a gameplay success. Need bounded stage/cancelled watchdog and valid scene ownership; do not merely enlarge time budget or swallow engine error. |

SCRIPT ERROR at `tests/verify.gd:558` aborts `_check_perf_probe`, so missed checks and sample count<802 are additional invalid coverage, not green or an acceptable assertion-count adjustment. `compile`, isolated components, production actor matrix, controlled death23 and full mission are separate scopes, not replacements for this legacy gate. No legacy source/gates changed in this checkpoint. FPS ownership fixes overlap another subsystem: keep triage explicit and repair with targeted native tests, no opportunistic weapons rewrite.

## R5b direct evidence / viable fixture repair (02:29 UTC)

The earlier eight squad-command failures now have direct cause evidence, not just a hypothesis. A diagnostic prefix on the exact official `-- --legacy-villa` entry printed: selected teammate hp0, is_downed=true, is_dead=false, original skin still valid, presenter not started. All three requests emitted `rejected/buddy_downed`. The old fixture was commanding an incapacitated teammate; production correctly refused. This prefix was explicitly stopped after the diagnosis (exit143), **not a full verify pass**.

A separate fresh actual-role/door fixture `buddy_door_commands.tscn`20/0 verifies healthy breach/crack+flash/frag through the real executor, actual door/Throwable/ammo state, and six explicit dead/downed rejection cases. No production command protection changed.

The legacy command fixture now creates a temporary live teammate, uses the production initial ammo-stocking physics branch, executes its existing unchanged door/throw assertions, then frees it. Early-return paths also free it. It does not revive or mutate the mission teammate. Rescue fixture similarly uses a new role instead of flipping is_dead/is_downed on an already stopped death presenter; temporarily moves the original out of rescue aim selection then restores its exact position/state. Revive counter asserts one new actual revive relative to its entry value, not an unrelated global literal. Default entry/settings/saves and production code unchanged.

Fresh official full `compile verify` run is still in progress at this checkpoint: compile72/0; old eight command assertions now all pass and rescue section passes. Remaining FPS/lifecycle failures are not hidden and still prevent global acceptance. Complete raw result will follow.

Diagnostic harness correction retained: first command omitted official legacy-map flag and therefore exercised legacy routes on the new formal villa, causing unrelated route failures; stopped and marked incomparable. An old controller shell was rewritten while running and emitted a shell syntax error on shutdown; corrected diagnostic process completed the required prefix independently. Neither failure is counted as acceptance evidence.

## Completed official run / updated open list

Full official runner `compile verify` on the combined #69 clip candidate and this fixture repair completed: import clean, compile72/0, **verify804/5**, exit5, zero engine errors/warnings,176.25 real seconds. No suite timeout in this run. The old eight command failures are gone; fresh subject rescue assertions also pass. Full raw result remains FAILED; no claim that all lifecycle timing issues are permanently solved by one run. The previously intermittent camera projection assertion happened to pass and is not declared repaired.

Remaining five assertions are exactly: viewmodel narrow-FOV expectation (75vs75), post-effect layer choosing hitmarker11 instead of real viewmodel compositor5, legacy ADS center-dot visibility, old primitive-barrel muzzle distance(.460m), manually driven old reload path(0px). They need current FPS ownership/geometry/instrumentation work, not relaxing character death or incapacitated-command guards. FPS feature production changes are outside this test-only character fixture repair.

The combined production runtime (now identical to #69 merged main797b65f) was recompiled72/0 with the additive Buddy/door fixture present, then its real execution/dead+downed rejection gate reran20/0, no engine errors/warnings. Full verify source and production runtime are identical to the completed804/5 run. R5b incremental merge blockers are cleared; final legacy suite remains explicitly red on the five listed FPS expectations.
