# G1 — Existing production clothing surface candidate

Scope: actual two original shirt modules from the 164-joint production wardrobe, not the 53-joint independent specimen. Pinned source: c3fda2263b1cd770b88c0e4efb5e7353df203c79, `assets/characters/hold/manifest.json`. Both source module sizes and SHA-256 match the production manifest. The source is CC0-derived MPFB V2 according to the embedded authoring metadata; this change creates an independent procedural normal texture and does not redistribute additional third-party artwork.

The candidate preserves the complete original base-color texture, geometry, UVs, weights, node tree, bones, inverse binds, material PBR base fields, and exact original buffer prefix. Each generated variant adds one 512px normal PNG (12,327 bytes): 16,638 additional serialized bytes per module for the subtle profile. Both sides use identical normal texture contents. No animation, collision, controller or game behavior changes.

Run from repository root (Pillow required):

```
python tools/character_visual_lab/g1_build_sleeves.py --source assets/characters/hold --out artifacts/g1-sleeves
```

This creates two separate candidate versions (0.35 subtle, 0.70 medium) and integrity JSON. It never edits the production wardrobe. The original texture is unmodified. Two complete generation runs yielded identical digests. On actual Godot 4.7.2, both subtle candidate glTF imports passed the exact mesh arrays, decoded base-color pixels, 164 bone names/parents/rest transforms and material field checks; the only new material feature is its normal map. The original check initially encountered unwritable editor profile errors; the clean isolated XDG rerun had zero ERROR/WARNING and emitted G1_PASS.

Three same-camera Blender Cycles 48-sample CPU actual-model renders were reviewed. Medium displays conspicuous periodic bands at mid-distance and is rejected. Subtle is a modest candidate, not a finished art upgrade; preserve original as default and inspect at more than one distance before adoption. This is clothing-only isolated asset evidence, not full character animation or runtime performance. No native GPU system was available. See the evidence JSON and comparison image. The next iteration should improve the textile appearance against actual original wardrobe with consistent material response and native validation; no unrelated demonstration assets.

Rollback: candidate output is independent; remove only the generated artifacts. Production code and original manifest are unchanged. No formal game integration is claimed.
