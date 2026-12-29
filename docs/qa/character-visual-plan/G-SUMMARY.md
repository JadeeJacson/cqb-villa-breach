# G stage — Existing character and first-person artwork, review status

This stage begins at F closeout `c3fda226`, and deliberately works on the repository's original assets rather than replacing them with detached art exhibits.

| Slice | Actual result | Adoption |
| --- | --- | --- |
| [G1](g1-production-clothing-surface.md) | Original two 164-joint shirt modules with unchanged geometry, rig and base texture; stronger periodic normal rejected | Original default |
| [G2](g2-production-textile-surface.md) | Non-periodic fabric candidate; 2,008 assertions each for embedded/shared; shared fine output 30.17% smaller than embedded, still larger than source | Strong texture rejected, fine optional |
| [G3](g3-original-wardrobe-overlay.md) | Original seven clothing/skin modules, 25,161 vertices / 47,494 triangles unchanged; 6,969 headless checks; reversible review manifest with exactly two changed modules, six tests | Separate review overlay only |
| [G4](g4-first-person-art-cache.md) | Actual existing first-person visual material callers share identical four 1024px source textures optionally; 8→4 image identities, exact source+mipmap bytes and separate material instances | Production-facing flag, default off |
| [G5](g5-existing-arm-palette.md) | Actual original 164-bone arm model, static material input comparison; matching palette is darker in CPU reference; actual arm resources verified | No palette change |
| G6 | Target Godot 4.7.2 restored, actual original arm mesh test verified; frozen-source consolidated visual-only contract | Native GPU still required |

## G6 target engine closeout

G5's first smoke used installed 4.8 due a transient workspace reset. The official **4.7.2 stable ed1daf0bf** binary was subsequently retrieved and verified by its reported version. Two new separate target-engine calls loaded the actual original two-mesh arm asset on both original material paths; both modes passed. On the exact target engine, two copies have four actual mesh instances, 164 joints, sixteen texture parameter bindings and four distinct ShaderMaterials; 8→4 image identities. Applying the material does not alter original mesh arrays, mesh identity, bind counts, or animation resource identity/count/length. No original animation clip was played.

A single isolated runner verifies the nine exact source Git blobs, copies only these files into a disposable minimal project, runs the original neutral G4 contract and actual source G5 contract in both modes (4/4), and records logs and a JSON summary. Two separate negative safeguards (changed pinned source and pre-existing output) passed. All normal target-version import and run logs have zero ERROR/WARNING. This is **not native rendering, full game, real frame-time, actual VRAM, or a new animation**.

One command from repository root, only if later useful (no separate art ZIP needed):
```text
python tools/character_visual_lab/g6_verify_arm_art.py --godot "PATH_TO_GODOT_4.7.2" --out artifacts/g6-arm-check
```
The output folder must not already exist. The runner requires the exact pinned source (including test files) for reproducible acceptance. Original mode is the unchanged default. To select the optional shared art cache, set `CQB_FPS_ARM_SHARED_TEXTURES=1` before starting a new process; remove it, or set 0 and restart, for original behavior. No change is applied to existing game user data or saved settings.

## Limits and recommended next work

The G1–G3 clothing candidates do not yet pass the whole-character art quality gate. G5 does not support blindly changing the original first-person palette. The only production-facing runtime edit in the G range is the opt-in resource cache (two existing material callers and one cache provider); original shaders, geometry, textures, animations, character state, physics, and other game code are untouched. Before G6, five commits changed 32 paths; other paths are tests/tools/docs. Same draft PR, main unchanged.

Native Forward+ visual confirmation is necessary before enabling the cache by default or adopting any appearance candidate. Existing first-person action animation and the third-person original character motion system were not replaced in G. Prior ragdoll ground-contact failure is unresolved. Do not count independent visual checks as completed first-person action replacement or whole game acceptance.
