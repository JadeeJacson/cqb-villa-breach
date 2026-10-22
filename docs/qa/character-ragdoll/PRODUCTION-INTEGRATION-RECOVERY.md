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
