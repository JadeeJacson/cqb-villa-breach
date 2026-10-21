# P0 checkpoint — sync repaired; final gate still pending

Same-tick production Enemy + real AR15 hitscan: original 33 checks / 32 failures, 16/16 direct head rays miss; repaired 33/0, zero misses. Explicit CollisionObject and CollisionShape transform flush in the native-rig port commit fixes deferred PhysicsServer transforms. No damage thresholds or shapes weakened.

Two full legacy verify runs on the sync/audio snapshot: 804 checks / 1 failure each. All previous three damage-ray failures pass. Remaining failure is the real mall GetawayTruck falling below the map without a CollisionShape, breaking its actual-position nav origin. Raw red logs retained; P0 NOT yet complete.

Verbose real pickup, foundation (110/0), feedback (212/0) exits: no engine error or ObjectDB warning after using the EXISTING AudioManager bounded native-playback drain, not sleeps or warning suppression. Main verify also routes final quit through that same contract (needs new run).

P1–P3 not yet accepted. Draft PR44 only; no merge.
