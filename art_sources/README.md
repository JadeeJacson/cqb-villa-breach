# Blender source workspace

M0's editable source is the versioned generator `tools/art/build_m0_sample.py` plus
`data/levels/m0_room_stair.json`. Running Blender creates `room_stair.blend` here and
exports the runtime text glTF to `assets/environment/m0/room_stair.gltf`.

This directory is intentionally excluded from Godot scanning. Generated `.blend`
and `.glb` intermediates are not committed through the text-only publishing path.
This is a reproducible engineering sample, not a claim that final binary art / Git
LFS versioning has been completed. Hand-edited production `.blend` assets will need
an end-to-end binary versioning policy before they become authoritative sources.
