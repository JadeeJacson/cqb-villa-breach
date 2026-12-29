# E7 – Architectural finishes, independent art specimens

Two original surface-art specimens address the earlier plain-column and ceiling finish feedback without changing any formal scene. The 0.664 m square × 2.4 m column specimen has a ceramic plinth/cap, recessed seams, wood edge veneer and matte plaster. The underside of the 1.816 × 1.2 m ceiling specimen has six flush cassettes: three plaster, two wood, one non-emissive frosted decorative insert with a narrow metal border. The backer is a specimen support, not a structural building or gameplay model. There are no visible hanging rails, floating labels, interactive elements, light nodes, emissive materials or collision in these assets.

## Source and reproducibility

Original geometry is generated in Blender 4.3.2. Existing repository texture bytes are from ambientCG CC0-1.0 (https://docs.ambientcg.com/license/): Plaster001, Wood062, Tiles078, Metal010; see `assets/environment/shared_pbr/v1/manifest.json` (blob a7482fd2de83df2e02fbd11c0ed6fc3703086df6). The builder validates twelve source SHA-256 values. Color is direct sRGB albedo, normals are linear OpenGL, and G/B of ORM supply roughness/metallic (AO R not wired). All source images actually embedded in each GLB are byte-identical to the manifest. The ceiling does not use the tile set. Both variants use the same finish maps and outer dimensions; only bevel subdivisions differ. Repeated independent builds produce identical GLB bytes. An initial CPU review exposed a coplanar core/top cap (black center); the core was shortened 40 mm so it stays behind both caps. The final column renders were regenerated after that correction.

| Specimen | High triangles | Low triangles | Reduction |
|---|---:|---:|---:|
| Column finish | 4,700 | 1,100 | 76.6% |
| Ceiling finish | 2,820 | 660 | 76.6% |

Five single-material mesh groups per specimen at each quality. Bevels in low tier have harder close-up highlights; keep high near the viewer and retain low as optional economy art. Geometry/file sizes do not establish GPU FPS or memory savings.

## Use (independent gallery only)

Blender:
```sh
blender -b --python-exit-code 1 -P tools/character_visual_lab/build_architectural_finishes.py -- --textures assets/environment/shared_pbr/v1 --output artifacts/architectural_finishes_lab
```
Copy or extract the four local GLBs into that directory; add `.gdignore` to keep generated binaries out of ordinary import. Open `scenes/labs/architectural_finishes.tscn`. F1 high, F2 low, F3 camera, F4 specimen. The ceiling is inspected from underneath; no asset emits light. Fixed studio illumination is confined to this art-only gallery. No runtime dependencies or edits to formal scenes.

Godot 4.7.2 actual isolated headless load:
```sh
godot --headless --path . --script tests/architectural_finishes_contract.gd
```
97/97 checks passed, zero ERROR/WARNING. Tests load the actual GLBs and verify five groups, scan maps, geometry, matching bounds, no bodies/light nodes/emission, camera and switching. This is not a whole-game regression or rendered Godot frame.

Eight actual exported-model Blender Cycles CPU images (900×720, 32 samples, fixed seed and lights) provide separate wide/detail views. No generated concept art or native GPU claim. `e7-evidence.json` records actual sizes, hashes, texture provenance, render hashes and engine evidence. The final assets are provided as a local package, not committed as large binary data.
