# E8 – Original upholstered bench art

Independent backless, three-seat furniture specimen (1.80 × 0.596 × 0.505 m). This is a decorative model, not a gameplay seat or collision object. The cushion meshes use closed, smoothly lofted rounded-rectangle cross-sections, a shallow crown, three separate continuous narrow welt seams, warm wood veneer platform, four matte legs and brushed-steel ferrules. No light, emission, interaction, collision or runtime dependencies.

## Material source and colorways

The source is the repository's existing ambientCG CC0-1.0 Fabric082A, Wood062 and Metal010 material set (https://docs.ambientcg.com/license/; `assets/environment/shared_pbr/v1/manifest.json` Git blob a7482fd2de83df2e02fbd11c0ed6fc3703086df6). Nine source SHA-256 values are validated before build and actual embedded GLB WebP bytes are verified, not merely named. Albedo sRGB, normal OpenGL, ORM G/B roughness/metallic; no AO wiring. The actual Fabric082A pattern is low contrast; do not mistake the understated fabric for a high-resolution scanned weave. Neutral preserves original color. Sage adds one explicit linear fabric `baseColorFactor=[0.42,0.55,0.48,1.0]` after export. It is a deliberate colorway, not an accidental double tint; no geometry, texture image or other material is altered. The unmodified neutral colorway is retained.

| Quality | Triangles | Sage bytes | Neutral bytes |
|---|---:|---:|---:|
| High | 6,368 | 1,095,852 | 1,095,812 |
| Low | 1,304 | 908,380 | 908,340 |

Low saves 79.5% of triangles and 17.1% of GLB bytes with the same bounds, 3 cushions, 3 seam paths and 5 single-material mesh groups. The low poly cushion curve/round welt appear harder at inspection distance; retained as optional economy art rather than a claim of GPU performance. Source geometry/repeat builds and palette equality are checked in the evidence script. These are no FPS or VRAM measurements.

## Independent reproduction

```sh
blender -b --python-exit-code 1 -P tools/character_visual_lab/build_upholstered_bench.py -- --textures assets/environment/shared_pbr/v1 --output artifacts/upholstered_bench_art_lab/sage --palette sage
blender -b --python-exit-code 1 -P tools/character_visual_lab/build_upholstered_bench.py -- --textures assets/environment/shared_pbr/v1 --output artifacts/upholstered_bench_art_lab/neutral --palette neutral
```

Add a `.gdignore` in the parent artifact directory to avoid ordinary editor imports of generated binary assets. Open `scenes/labs/upholstered_bench_art.tscn`. F1 high / F2 low / F3 fixed camera / F4 palette. These controls belong only to the independent display. The initial default is sage high; palette and geometry can change independently and the camera is preserved.

```sh
godot --headless --path . --script tests/upholstered_bench_art_contract.gd
```

Actual Godot 4.7.2 isolated loading and checks: 104/104, no engine errors/warnings. All four GLBs are loaded. Geometry/mesh/scan maps/bounds, actual palette, camera, no physical or light nodes/material emission are checked. Eight actual re-imported Blender 4.3.2 cycles CPU 1000×720 renders, 48 samples at fixed seed 27, cover both palettes × two qualities × two angles. No native Godot image, full game start or GPU benchmark claim. Binaries are delivered in the local asset package; no binary commits or formal game scene changes.
