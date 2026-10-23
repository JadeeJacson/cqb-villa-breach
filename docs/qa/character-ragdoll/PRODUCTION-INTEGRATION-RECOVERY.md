# Production death integration — recovery checkpoint (WIP)

Base: main `251ab161a22d90067a42e77ee4f45f38293beb73`.
Recovered targeted historical patches onto current main; preserved Buddy `_command_end("failed", "buddy_dead")`. Old integration branch remains unchanged.

## Scope
Enemy / Hostage lethal callbacks and Buddy bleed-out use P5 handoff -> DeathPresenter -> CharacterRagdoll. Shared scene registry: 12 corpses, 120 s, active target 6 / hard 12. Existing gameplay death/scoring remains authoritative. Legacy visual fallback remains if setup rejects. Weapon CPU snapshot callback reuses production drop path.

## Test status
This is a recovery checkpoint, not engine acceptance. Original sandbox and unfinished mission process were lost. Historical recorded production test 16/0 and isolated suites 7985/0 are NOT new results for this recovery or latest main. Historical mission had scaled_skeleton rejection; scale-drift tolerance restored (0.1%, rejects nonfinite). Full mission and post-tolerance isolated rerun remain pending. Official Godot 4.7.2 was reinstalled and reports 4.7.2.stable.official.ed1daf0bf.

## Review gates still open
- Confirm no stale gameplay access when registry retires actor.
- Keep compatibility ports / blindfold / cuffs tracking physics without animation rewrites.
- Buddy pre-death downed tween must not overlap physical death.
- Validate scale acceptance/rejection with explicit regression.
- Compile + production fixture + 23 isolated suites + affected gameplay / formal mission.

Known historical strict suites verify_ragdoll 389/10 and verify_arm_clearance 28/2 are not repaired by this checkpoint. Windows/RTX4060 and rendered quality not certified. Old morale/route fluctuations stay separate and are not dismissed by retry.

## Recovery
All runtime/test changes are in this branch, not main. Do not merge until new verification and lifecycle review close. Revert this checkpoint commit on the branch to roll back (no save-format or default-entry changes).

## Review follow-up (current branch, not engine accepted)
- Replaced duplicated 16-part bone map with configured `profile.segments`; fixes abdomen velocity using spine02 instead of profile spine03.
- After physical takeover only compatibility ports sync; animation, IK, action timelines remain stopped.
- Skin tree exit clears adapter actor reference, clears animation caches and hides legacy attachments while leaving authoritative CharacterBody for mission accounting. Hostage blindfold avoids freed skin.
- Track/kill Buddy fall/revive root tween before death; preserve new main command outcome callback.
- Once physics starts, registry failure cannot stack legacy death tween.
- WeaponMount resolves on spawn-frame death even before visual update caches it.
- Production fixture now has 29 checks including motion mapping, tween competition, port follow, retirement and cold/spawn-frame release. **This expanded fixture has not been executed locally yet.**

## New native evidence
Official engine: `4.7.2.stable.official.ed1daf0bf`; official zip SHA256 `cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4`.
Minimal native project used actual ragdoll module/dependencies from main, no mesh or mock replacement for validate_profile. Original module: checks=10 failed=3 exit=1; modified module: checks=10 failed=0 exit=0. Logs in `native-scale/`. This only accepts the scale contract, not full physics/visuals or gameplay.

Gate verdict function probed independently: 8/0 (good marker, under-count, nonzero failures, engine error, timeout, absent marker, duplicate marker, production fallback warning). Python syntax compiled. Not a Godot production compile result.

## Execution constraints and next gate
Private archive download without authentication returned 404; no credentials copied or guessed. MCP directory downloads recovered the standalone physics module, not the full project. The server also returned HTTP429 during bulk reads. Full local runtime fixtures therefore remain pending; no bypass using old test counts. An attempted push including `.github/workflows/production-death-integration.yml` was rejected with HTTP403 at Git tree creation. No CI run is claimed. The proposed workflow is retained as an inert `production-death-integration.yml.example` alongside this document; it is NOT an installed GitHub workflow. It would check out the complete project and run import/compile, scale contract, expanded production fixture, controlled death suites, and verify/ops/ui/buddy/blood with artifacts. Publishing/enabling CI needs connection permissions approved by the user/owner; do not route around the denial. Formal three-round villa mission remains a separate mandatory pre-merge gate after that. New script UIDs still need actual complete-project import and commit; no fabricated UID.

Reproduce contracts: `python3 tests/run_production_death_ci.py --godot /path/to/godot-4.7.2 --out /outside/project/contracts`. Isolated physics: `python3 tools/qa/run_death_systems.py --godot /path/to/godot-4.7.2 --out /outside/project/death`. Formal mission: `godot --headless --fixed-fps 60 --path . res://tests/villa_round2/play_full_mission.tscn` with timeout, complete markers and engine/fallback-log inspection. Do not merge this Draft while these review gates remain open.


## Latest owner-directed main integration — 2026-10-22

The user explicitly authorized this integration into main ("都可以接入main了，你可以测试"). Earlier mandatory pre-merge wording above records the prior Draft checkpoint; this later instruction supersedes that merge disposition, not the truth of unexecuted tests. Production integration is being delivered as WIP, with full import/compile, 29-check real-role fixture, affected gameplay suites, three-round mission and Windows/rendered acceptance still open. No unexecuted gate is labeled passed or silently deleted. See `MAIN-INTEGRATION-20261022.md` for newly executed isolated regression evidence and the post-merge acceptance backlog. #59 is merged and retained in the synced branch.
