# SCAR-L v1 — source

FN SCAR-L (Mk 16 STD) NPC rifle, modelled fully procedurally in Blender from
real-world dimensions (889 mm overall, 355 mm barrel, 5.56 STANAG 30rd).
No shared gun-kit parts and no external models/textures were used.

## Build

```bash
blender -b --factory-startup --python tools/build_scar_l.py   # writes scar_l.blend + scar_l.glb next to the workspace copy
blender -b scar_l.blend --python tools/render_previews.py     # studio preview renders
```

The game asset is a single-file embedded glTF:
`assets/models/weapons/scar_l_v1/scar_l.gltf` (buffer as base64 data URI,
same convention as carbine_v1). Blender 4.2 only exports GLB / separate
glTF, so the embedded file is produced by exporting separate glTF and
inlining the .bin as a data URI; geometry and nodes are unchanged
(verified in Godot 4.7.2 headless: 12 nodes, 4,104 triangles,
AABB 0.106 x 0.428 x 0.893 m, muzzle -Z).

## Layout

- 12 named nodes; moving parts (Bolt, ChargingHandle, Trigger, Selector,
  Magazine, FrontSight, RearSight, Stock) have their origins on their
  pivots — see `assets/models/weapons/scar_l_v1/interface.json`.
- 8 procedural PBR materials (FDE two-tone + black steel/polymer), no textures.
- NPC/world budget: 4,104 tris (limit 6,000).

## Known simplifications (v1)

- No high-poly normal bake; detail is geometric + material separation.
- Muzzle-brake slots are dark insets, not real cuts.
- Stock is modelled extended; length adjustment is not a separate part.
- The .blend is the build output of the script (gitignored here, same as
  carbine_v1); the script is the source of truth.
