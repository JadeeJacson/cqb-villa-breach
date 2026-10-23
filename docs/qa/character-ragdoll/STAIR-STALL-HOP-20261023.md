# Stair-stall forward hop — WIP

Scope: real Enemy/Buddy navigation motors and the automated main-game Player operator. Player production movement is unchanged. This is not a general wall vault or a completed character-module certification.

Shared query-only guard requires sustained grounded forward blockage, two ascending static treads, full capsule overhead/forward clearance and both sides of tread support. Doors and blocks_mantle contacts are rejected. The motor owns actual velocity/gravity/move_and_slide; the operator sends the existing jump action for one physics frame. No teleport, collision bypass, door-state rewrite, navigation-target rewrite, or mission counter rewrite.

Cooldown 1.4 seconds; at most two launches per one-metre anchor. Stopped/protected/downed/dead contexts do not launch. Existing side-yield, door handling and repath/give-up remain fallbacks. AI launch 5m/s with gravity18; bounded forward speed2.8..3.5m/s during flight, ending on actual landing or after0.8seconds. This is a small gameplay hop, not a new authored airborne animation.

## Baseline / evidence in progress

Initial fixture attempts were invalid (map queried before synchronization, then path-point tolerance too short for authored sloping navigation); preserved, not counted as valid bug evidence. Corrected fixture checks synchronized navigation ownership and primes actual NavigationAgent path. Identical valid fixture on unchanged main79: 12 checks / 2 failures; Enemy and Buddy physically reach the first riser then stall. Candidate: 12 / 0, both jump and land; max horizontal steps below0.048m. Normal production Player walks up without needing a hop (max horizontal step0.060m).

More negative tests and full regressions pending. This checkpoint must not be treated as acceptance. Previous strict ragdoll389/10, real GPU/Windows and simultaneous-death CPU spikes remain separate open limitations.

## Checkpoint 2 — guard and actual operator input

Guard fixture31/0: walls, single crate, ceiling, door metadata, narrow tread, flat floor, descending stair geometry, occupied receiving area; stopped/protected contexts, short stall, cooldown retained across pauses, and two-attempt cap. Final broad matrix will rerun the enhanced descending geometry. Actual Enemy/Buddy physically hop and land within the two-launch limit.

Operator input fixture explicitly pre-ages only the helper stall clock while holding real grounded stair contact; it is not evidence that the naturally traversable Player route gets stuck. It exposed a genuine candidate bug: `_wants_crouch` is a method, not a bool field.10/3 failed twice; corrected invocation `_wants_crouch()` gives10/0, one real jump Input pulse, Player motor velocity5.5m/s, grounded landing, maximum horizontal step0.060m and released input. Combat cancels old recovery intent. No actor position/velocity is changed by the operator recovery code.

Full compile72/0; current broad legacy verify failed738/9 (also below the runner802 minimum), without engine errors. Existing FPS/morale/surrender timing issues must be compared and retained; NOT accepted as green or yet called unchanged. Remaining tests running; draftPR81 only, not merged.

## Checkpoint 3 — airborne downed/revive boundary

Actual jump→death test22/0 for Enemy/Buddy, forward/upward root velocity preserved through P5, idempotent release/retirement and no dead motor restart. An initial navigation-readiness timeout22/1 is retained. Setup now waits bounded real wall time (10seconds/6000physicsframes), not just90 unthrottled simulation frames; movement/natural-stability deadlines are not extended.

Actual jump→Buddy downed→landing→revive→death exposed a real new integration risk11/4: the old downed early-return stopped gravity in air and retained stale hop intent. Recovery is cancelled on downing/revive/death. Living downed capsules retain vertical momentum and normal gravity/collision without navigation or forward drive. The real presenter remains the sole owner after death.

Intermediate11/1 was a fixture misclassification: a capsule slides BACK5.1cm off the riser under gravity, with final velocity zero. The corrected directional assertion still rejects forward motion over3cm and nonzero horizontal drive; it does not demand artificial static contact. Original failed log and actual displacement retained. Final11/0.

Door-turn fixture11/0 initially leaked4 native audio references (WAV/playbacks); original main baseline had no warning in the sampled run. Only its premature get_tree().quit was switched to the already-established AudioManager.request_quit drain. Final11/0 with no warning; no Door/ai_common/audio production logic changed.

These are checkpoint results. Final same-source full regressions, baseline legacy comparison, and merged-input fingerprint verification still pending. DraftPR81 remains WIP.

## Checkpoint 4 — continuous uphill profile

Six real0.18m risers at0.25m tread depth (not only a short three-step isolated obstacle): candidate14/4, both AI unable to launch. Full-capsule apex sweep at1.15m incorrectly includes higher subsequent risers beyond the receiving tread. Corrected receiving sweep0.85m, still full capsule and two-sided support, all actual flight governed by collision. Same six-riser fixture14/0, both AI physically reach1.08m platform; horizontal per-frame maxima below0.048m. Normal Player again walks, no forced jump. The retry cap remains per one-metre anchor, not a global two-hop limit for an entire staircase.

Mixed-source v2 validation was intentionally terminated after this new source correction; its partial804/5 legacy result is retained, not a completed final combination. Final frozen v3 restarted from import/compile and will own the release result. Original main79 legacy control804/6 is independently recorded. No claim that the old aggregate is green.

A scoped executable runner tests exact counts/one completion marker, nonzero exits, timeouts, engine errors/warnings and source immutability;10 pure verdict negative tests pass. Reproduce with:

```sh
python3 tests/run_stair_stall_hop.py --godot /path/to/Godot_v4.7.2-stable --output /outside/project/stair-hop-qa
python3 tests/test_stair_recovery_runner.py
```

Visual boundary: this slice implements motor/input recovery, not an authored takeoff/airborne/landing animation. Existing character appearance/locomotion is retained. Full production-renderer multi-angle stair visuals, hardware/manual input/audio and strict natural ragdoll stability remain unaccepted.
