# Reusable optic and ejection interface revision — 2026-10-21

The AK visual polish remains unchanged. This revision makes attachment/effect integration reusable rather than adding another AK-only offset table.

- Added `WPN_OpticSocket` to the receiver-mounted rail.
- Added `WPN_EjectionPort` at the visible right-side ejection opening; local `+X` is the casing launch direction.
- Registered `none`, the embedded compact reflex, `sq01_frameless`, and `sq02_thinframe` as selectable optic modes.
- Shared square-reflex assets now mount at the same semantic socket on any weapon family that provides it.
- Removed the duplicate AK-only rail from the FPS adapter; the rail belongs to the weapon and the optic belongs to the attachment registry.
- Kept `optic.gltf` mandatory for this v1 package because it currently also carries legacy base details. Only the sight meshes are toggled. A future regenerated package splits receiver rail/base details from the optional sight module.

## Contract checks

The current AK core exports 12 `WPN_*` anchors. The loader validates every anchor declared by `interface.json`; contract-driven anchor creation remains as a compatibility path for older generated packages. Regression coverage exercises no-optic mode and both shared square-reflex variants, and checks that the casing anchor points along local `+X`.

## Validation boundary

JSON and glTF structure were validated in the agent environment. Godot 4.7.2 and Blender 4.5.4 executables were not available there, so engine import, optical projection, casing FX and a future Blender regeneration still require the existing project test commands before this draft is made ready.
