# Frozen production checkpoint — strict P0–P3 dedicated gates green

Five new strict suites: 108 assertions, zero failures, zero engine errors/warnings, correct process exits. Every production .gd SHA256 in source-sha256.json matches the frozen test snapshot. Full main, legacy character, formal villa and repeat verify runs are underway; not yet a final all-green declaration.

The nominal thin-box-bottom support rule initially rejected the real toss. Exact PhysicsServer body/shape transforms match node data: a genuine resting box overlaps its padded nominal AABB by 0.05467m while collider center is above floor. Changing shape margin had no effect and was REVERTED. Support validation now explicitly requires oriented collider center above support (5mm), supported slope <=35deg, at most18cm nominal bottom gap, low real velocities and a real ground ray. Buried centers, high/floating and unsupported shapes reject before claim. This is a refined new support semantic, not a relaxed old damage/navigation threshold. All eight PhysicsServer landings and continuous real toss now pass; raw AABB red and diagnostic preserved.

New weapon_pickup test teardown also uses existing AudioManager.request_quit, removing its remaining native playback warning without suppression.

No new unrelated tactical/ragdoll/FPS work. No auto merge. Visual captures use these frozen scripts; offline GL/llvmpipe is not target-hardware performance.
