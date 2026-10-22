# E-06 throw chain checkpoint

Real grenade input -> prepare/pin-pull -> release at 420ms -> recovery at 850ms. Dedicated hand/held-grenade viewmodel channel, not conflicting weapon/reload tweens. Ammo is spent only on a valid release; duplicate throw/fire/reload/switch inputs are blocked while throwing; death before release cancels without spending. Real sphere clearance prevents spawning through adjacent walls. Legacy explicit crack-door insertion is retained and clearance checked. Shared original procedural flash/frag silhouettes are used in hand and world, with live bounce feedback and legacy 1.7s/2.1s fuses.

Targeted test snapshot before the final sound/shadow additions: effects19/0, buddy22/0, vision25/0, throw18/0; no errors/warnings. Buddy adds actual unsafe-hostage refusal without spending and actual commanded arrest. The final added SoundBus hearing event and short-lived explosion-light shadow enablement are pending recheck in this checkpoint, NOT claimed covered by earlier logs.

Full-villa existing round2 suite completed all 11 suites on restored real assets, with no errors/warnings; play_full_mission27/0 includes three actual winning cycles. This run predates final SoundBus/shadow additions. It is not Windows or target-GPU acceptance.

Software GL rendered actual meter/bright/flash/recovery/settings fixture17/0. One Xvfb vsync-driver warning remains in that early capture. Updated capture now keeps the real FP weapon camera active and includes throw frames. Default Forward+ renderer and final regression are running next; no final completion claim yet.
