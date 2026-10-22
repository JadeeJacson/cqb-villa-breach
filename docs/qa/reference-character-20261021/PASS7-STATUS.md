# Armed hostile enemy · animation and ragdoll validation

**Status: isolated enemy candidate; not merged into production gameplay.**

## Appearance and equipment

- Recolored to a distinct hostile palette: charcoal-olive uniform, worn brown carrier, tan webbing, dark-rust reinforcement, blackened helmet/hardware, dark leather boots and gloves.
- No real-world organization insignia or extremist symbol.
- Added the repository's existing `10_TrainingRifle.gltf`, bound to the unchanged 164-bone rig.

## Godot 4.7.2 test

Tested with official Godot `4.7.2-stable` under Linux/OpenGL compatibility rendering (Mesa llvmpipe).

- Imported all 9 source clips: aim, crouch ready/walk, cuffed, finger articulation, kneel, look, ready and walk.
- Played ready, walk and aim in sequence before death.
- Configured the existing 16-body / 80 kg ragdoll profile without error.
- Detached the skinned rifle to an independent 3.2 kg rigid body at death.
- Captured 130 rendered frames over 6.5 seconds.
- 164 bones; 16 physical bodies; no non-finite body positions.
- Maximum body extent: 1.8067 m; minimum body Y: 0.0293 m; no floor escape or physics explosion.
- Final state: frozen. Stop reason: the existing 4-second safety timeout (`timeout_forced`), not natural-rest detection.

The GIF was generated from the actual Godot capture, not from Blender or a concept render.

## Limits

This is an isolated laboratory run. It does not integrate enemy AI, damage, navigation, hitboxes, spawning, networking, LOD or production performance. The safety-timeout freeze should be retained or tuned only with broader gameplay testing.
