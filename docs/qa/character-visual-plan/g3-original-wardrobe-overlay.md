# G3 — Actual production wardrobe compatibility and reversible overlay

This stage uses seven real, existing clothing/skin modules from the production wardrobe manifest, including the two original shirt surfaces and the five additional original head/neck, gloves, trousers, cuffs and garment-edge modules. Each source was verified against the pinned original manifest's SHA-256 and byte size. It does not replace the character with any previous independent 53-bone sample. It also intentionally omits the remaining wardrobe objects; these stills are a **partial wardrobe**, not a complete game character or native gameplay capture.

Six fixed-camera Blender Cycles CPU images (48 samples; full and front/back upper views) compare the same original partial wardrobe with the G2 fine material profile. All seven actual meshes in all six images retain identical mesh names, 25,161 vertices, 47,494 triangles, bone names/parents and identical local bone rest matrices (sampled max difference 0). The candidate retains the base color of the original and adds mild irregular detail. Full outfit and native rendering remain unverified. The incomplete neckline and missing remaining garments are visible in both variants; this partial montage cannot establish whether these are visible in the final game. This stage does not promote the candidate.

## Review overlay (never automatically installed)

From repository root, generate G2 shared candidate first:
```text
python tools/character_visual_lab/g2_build_textile.py --source assets/characters/hold --out artifacts/g2-textile --shared
python tools/character_visual_lab/g3_stage_wardrobe.py --manifest assets/characters/hold/manifest.json --candidate artifacts/g2-textile/fine --out artifacts/g3-review-overlay
```
The new output folder contains two candidate modules and their two shared textures under parts/, an updated review manifest with the exact new SHA-256/length for those two modules, the untouched original manifest byte copy, and a report. All other eleven manifest entries and all other fields remain identical. It never writes original files and refuses to overwrite an existing output folder. The generator explicitly checks geometry, skin, nodes, accessors, old buffers, old images and materials; verifies shared texture names/content digest; rejects stale source or additional material changes. It does not automatically patch or run the game. Repeat generation yielded byte-identical overlay output. Six positive/negative unit tests passed.

The actual staged files plus the five unchanged clothing modules loaded in a new Godot 4.7.2 isolated project as two groups of seven. 6,969 assertions, no errors/warnings: all 164-joint skeleton names, parents/rest transforms match within the original group; old/new surface arrays and unchanged PBR fields are identical, only the two candidate materials gain normal maps. This is a real glTF loading contract, **not** the actual game's character loader, full animation playback, native GPU/FPS, or any gameplay acceptance.

The review overlay is suitable for later deliberate adoption after closer visual checks, rather than replacing the default prematurely. No actual game source or character manifest is changed by this commit. Existing system behavior is preserved.
