# Square reflex V1 — scoped QA

Final inputs are pinned by SHA256 in `final-summary.json` and `structure.json`.

- Official Godot4.7.2: fresh isolated cold import 0 errors / 0 warnings; 37 named-interface and CPU optical checks / 0 failed. This is not 37 full-game scenarios.
- Actual Mesa llvmpipe Compatibility rendering: 6 states (two models × 127mm, 254mm, 40mm lateral offset); 0 failures. Aligned lens red-point centroid error 0px in these captures, out-of-aperture lens red pixels 0. Audit covers the complete projected lens region, not the physical red emitter filter on the deck. One VSync capability warning remains and is explicitly not hidden.
- Structural glTF audit: all 3 models self-contained, finite positions, valid indices, identity node scales, 0 zero-area triangles, named anchors checked. This is not closed-surface or full triangle intersection certification.
- Standard binary GLBs reimported in Blender; native asset library contains 3 Asset Collections with custom previews and identity source roots. The existing AK reference is not embedded into that source library.
- Product previews and AK-core-only mounting previews are real Blender renders, not gameplay images. Godot screenshots are actual isolated runtime frames, not composed reticles. Representative images inspected individually.
- `first-failed-*` preserves initial missing-node, whole-frame red-filter false positives, and degenerate triangle failures. Naming, pixel ROI and bevel-width fixes were rerun rather than relabeling failure as success.

Not accepted: original FPS player/ADS animation replacement, reload/shooting, all optical boundary/FOV/GPU combinations, Windows, weapon mechanical clearances under all animations, final draw-call/LOD optimization, production or full-game regression. Binary assets are delivered through Notion/ZIP, not claimed to be Git LFS committed.
