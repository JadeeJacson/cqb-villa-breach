# Checkpoint 2 — P1/P2/P3 source in progress, not final acceptance

P0: standalone real truck initially falls to -24.010m with no collider (2/2 fail); adding its missing chassis collider holds it at 0.497m (2/0). Actual mall navigation assertion now passes at the real truck origin, not a fabricated nav fixture. New full legacy verify: 804/1, zero engine errors/warnings; a separate 13.47s actual AI avoidance stall surfaced. Original threshold retained. P0 full stability gate still open.

P1: single-spine bend reduced 70 to 38 degrees while distributing the same overall arc. Gaze sampled max frame step drops 76.16 to 2.67 degrees; no limb scaling; support foot drift below 6mm; original rifle recovered. P1 GL continuous engine render recorded and first reach frame inspected; final source needs re-recording after P2 lower-body fitting.

P2: eight real PhysicsServer landings plus slope/step/two wall sides/narrow/buried/airborne tests. Ground support/height checks and normal-oriented foot fitting added. Current 41 checks / 2 failures: two valid rolled rifles have a below-floor NODE origin; must validate real collider geometry, not loosen thresholds blindly. Do not claim environment gate complete.

P3: real Enemy/Buddy/formal subclasses/Hostage matrix 27 checks / 1 failure before repair. Bound-hostage moving→standing snaps a joint 0.3546m because standing_bound switches from native locomotion to a forced static pose. Keep standing_bound on the same native locomotion/idle blend with bound-hand layer; suppress incompatible aim/lean/crouch while bound. Green run pending.

No auto merge. Raw reds preserved. No main state/tactical/FPS/ragdoll expansion.
