# G5 — Existing first-person sleeve asset color correspondence

The actual repository has a separate first-person hand/sleeve asset `assets/fps/ak/hands_v4/arms_ads.gltf`, not the detached 53-bone study. Its Git blob was verified. It contains the original 164-joint skin, two meshes, and an original animation resource. The render only uses the static rest mesh for material comparison; no clip was played, replaced or evaluated. Gloves are deliberately excluded from the render because their runtime shader is separate.

The actual body shirt base color and original first-person packed fabric detail channels differ significantly. The data texture's R/B channels drive color variation and G drives roughness; it must NOT be used as an RGB color texture. A uniformly sampled non-cuff input calculation, using the existing shader's base color multipliers, finds the original body color mean encoded RGB (0.16290, 0.23349, 0.24525) vs the original first-person estimated output (0.31117, 0.36424, 0.32178). A mathematical matched reference input is (0.150349, 0.216844, 0.227927). This is a material input calculation only, not an actual screen pixel prediction, not actual UV area-weighting, and not a production color choice.

The actual static original sleeve mesh was rendered under identical camera/lighting with current and matched color inputs in Blender Cycles CPU 48 samples. The original body shirt is shown separately as an appearance reference. The reference Blender graph implements the original fabric albedo multipliers, cuff mask, roughness, normal texture and color conversion, but deliberately omits the seam/stitch/rib additions and GPU renderer details. The matched color is closer in hue, but darker in the isolated view; do not update the original shader based on this result. The original and hypothetical candidate images are not game screenshots.

## Actual arm resource verification against G4

The exact G4 pure visual material modules and actual arm glTF were loaded in a disposable minimal project. Original 164-joint skin and both actual meshes loaded twice, using one real material script on each copy. The shared opt-in returned four unique texture resources versus eight in original mode; four independent shader materials and sixteen texture bindings remained. Source mesh arrays, mesh instance references, skin bind counts, and animation resource identities/track counts/durations were unchanged by cosmetic material application. No animation playback or game scene executed.

**Version caveat:** the available environment was reset; target Godot 4.7.2 binary from G4 was no longer present. This secondary smoke uses actual installed Godot 4.8 stable (6b1d9928d), zero ERROR/WARNING. G4's prior target-version isolated material test remains valid, but G5's actual mesh-loading smoke is not a target-version 4.7.2 or native GPU result. The GPU/device and display are unavailable.

No runtime source or assets are changed in G5. The mathematical palette reference is for future visual review only, not an adopted candidate. The existing first-person material cache remains opt-in (G4). Source code, hashes, comparison and independent load test are retained for native review.

Reproduce the reference from the repository root (NumPy/Pillow and Blender):
```text
python tools/character_visual_lab/g5_palette_audit.py --shirt assets/characters/hold/parts/02_Combat_Shirt_Left.gltf --tiles assets/fps/ar/arm_materials/material_tiles.json --out artifacts/g5/palette.json --export-tiles
blender -b --python tools/character_visual_lab/g5_render_palette.py -- assets/fps/ak/hands_v4/arms_ads.gltf artifacts/g5 original artifacts/g5/original.png
blender -b --python tools/character_visual_lab/g5_render_palette.py -- assets/fps/ak/hands_v4/arms_ads.gltf artifacts/g5 matched artifacts/g5/matched.png
```
