# AK exterior polish checkpoint — 2026-10-21

Scope: refine the existing `realism-ak-v1` exterior candidate toward the producer-provided, rights-cleared visual direction. No third-party mesh, texture, logo, marking, or image pixels are redistributed. The two screenshots were used only as visual direction and are not committed.

## Visual changes

- Reshaped varnished fixed stock with a real rounded through-slot, rubber buttplate and tread.
- Matching wood pistol grip; fuller lower/upper handguards with authored side reliefs.
- Opened the existing side-clamp optic bridge, added a continuous fine top rail, and authored a compact brand-neutral open-window reflex sight.
- Refined muzzle device, front assembly silhouette, receiver-side hardware and the already separate charging handle/selector.
- Preserved the curved detachable magazine, external ribs, semantic module split, and the ten `WPN_*` anchors.

## Build result

Blender `4.5.4 LTS` completed `REALISM_BUILD_DONE`.

- 109 mesh objects
- 27,228 triangles
- 10 anchors
- Five self-contained UTF-8 glTF modules: `core`, `foreend`, `furniture`, `magazine`, `optic`
- Embedded binary buffers and embedded PNG images decoded to their declared lengths.
- Source triangulation rejected unresolved zero-area triangles before export.

## Visual inspection

Rendered with Blender 4.5.4 using Mesa llvmpipe at 1280×720. Side, opposite-side and three-quarter hero views were opened individually. The first opposite-side render was rejected because the studio backdrop occluded the model; the backdrop was removed and that view was rerendered. Final views show the complete silhouette with no clipping by the frame, a true stock opening, readable wood/steel separation, intact magazine curvature, continuous optic bridge, and no missing model half.

## Boundaries

This is still exterior game art, not manufacturing/assembly data. Production first-person hand contact, reload intersection, ADS optical behavior, Godot 4.7.2 import, Windows/RTX 4060 frame time, authored LODs, baked normal maps and unique wear textures remain separate acceptance work.
