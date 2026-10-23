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
