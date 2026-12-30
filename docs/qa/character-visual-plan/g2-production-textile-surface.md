# G2 — Original wardrobe textile detail and shared-texture packaging

This is based on the same production 164-joint left/right shirt modules verified in G1. It does not alter any animations, weights, skeleton ports, controller, collisions, or game behavior. Original glTF buffers and image bytes are retained, with only candidate material texture references added. No external artwork was used: the deterministic random field is original procedural material authoring, with actual source color retained. Both source SHA-256 and lengths are checked against the real wardrobe manifest.

Three fixed-camera CPU renders at the full-sleeve and close distance were inspected (six images, Blender Cycles CPU, 48 samples). The stronger 1.5 version looked mottled rather than like realistic cloth; rejected. The fine 0.75 variant has less regular surface variation than G1, and average encoded RGB is within 0.002 of the source. However the result is still a conservative textile shading improvement, not a new garment model or qualified close-range photorealism. Keep the original default. Neither candidate was promoted or linked into game startup.

A shared-file candidate packaging option avoids embedding the same two textures twice: the fine pair is 3,316,046 B embedded and 2,315,621 B shared (-30.17% vs embedded candidate, **still +600,639 B over original pair**). Both new texture files match the embedded PNG bytes exactly. Four material/geometry comparisons (embedded and shared each independently) passed 2008 assertions in actual Godot 4.7.2 headless; checks include exact mesh arrays, 164 bone names/parents/rest transforms, PBR fields, expected color/normal textures and normal scale. Zero ERROR/WARNING. Not native GPU, FPS, VRAM, or full game acceptance.

From repository root, with Python Pillow and NumPy:

```
python tools/character_visual_lab/g2_build_textile.py --source assets/characters/hold --out artifacts/g2-textile --shared
```

Both variants generated in separate subdirectories; shared form needs two companion PNGs beside each pair. Omit --shared to produce self-contained glTF. Repeated embedded generation was byte-identical. Candidate output must stay separate from original wardrobe; source files remain untouched. See exact evidence and G2 comparison board. A later candidate should prioritize end-to-end artwork on the actual existing wardrobe, not further arbitrary strength variants. Existing resource adoption needs an explicit reversible path and native visual acceptance before default.
