# Blender source workspace

M0's editable source is the versioned generator `tools/art/build_m0_sample.py` plus
`data/levels/m0_room_stair.json`. Running Blender creates `room_stair.blend` here and
exports the runtime text glTF to `assets/environment/m0/room_stair.gltf`.

This directory is intentionally excluded from Godot scanning. Generated `.blend`
and `.glb` intermediates are not committed through the text-only publishing path.
This is a reproducible engineering sample, not a claim that final binary art / Git
LFS versioning has been completed. Hand-edited production `.blend` assets will need
an end-to-end binary versioning policy before they become authoritative sources.

## Furnished villa living wing

`tools/art/build_villa_living.py` + `data/levels/villa_living_wing.json` author the
complete editable `villa_living.generated.blend`, including a visible scene layout
and a separate hidden reusable asset library. Source maps are packed in the
`.blend`; only the explicitly generated filename is overwritten. Save hand edits
under another filename; manual binary source versioning/LFS is still unresolved.

First prepare the hash-checked Poly Haven CC0 maps in an external cache:

```bash
python3 tools/art/prepare_villa_textures.py --cache /outside/repo/villa-textures
blender --background --python tools/art/build_villa_living.py -- \
  --project /path/to/cqb-villa-breach --textures /outside/repo/villa-textures/processed
python3 tools/validate_villa_art.py
```

The `--offline` texture-preparation option requires the complete original cache.
The runtime has no download step and no Blender requirement. Five text glTF
material libraries hold the actual shared images; furniture geometry binds them
by validated names in Godot. All runtime buffers/images are self-contained data
URIs, not remote dependencies. Full provenance and derivative checksums are in
`data/art/villa_texture_sources.json`. See `docs/VILLA-ART-SLICE-2026-10-14.md`.
