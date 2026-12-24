# Decorative bottle: glass silhouette and liquid fill

The glass used legacy winding and an overlapping extra sector. Its two liquid cylinders were separated between 68 mm and 74.5 mm, leaving a detached red plug under the neck. The new shell keeps the exact authored outer profile, material, label, and foil closure. A single volume now follows the narrowing shoulder to the same 129.5 mm level. There are four mesh nodes instead of five and 496 triangles instead of 572; these are source mesh counts, not a frame-rate claim.

Godot treats clockwise triangle winding as front-facing ([ArrayMesh reference](https://docs.godotengine.org/en/stable/classes/class_arraymesh.html)). This change opts only the bottle into the existing outward winding helper rather than changing shared geometry defaults. The dedicated test reads the actual factory output: zero reversed/degenerate shell triangles (parent: 238/34), welded edge closure, material identity, original dimensions and 480 radial samples through the fill. The label and closure are untouched.

**Scope:** Godot 4.7.2, an isolated factory fixture, not the full game. Dedicated check: 13/13 including native GLB export. Related factory checks: vase 22, mug 42, plates 36, frame 34, books 119, radio 60; all passed. No Windows or live gameplay capture. The comparison below uses native GLBs rendered with identical Blender CPU camera and lights, not Godot's realtime refraction pipeline.

![Before (left) and after (right); native exported meshes](bottle-fill-preview.jpg)

Run the focused check with `godot --headless --path . -s res://tests/props/test_bottle_fill.gd` (append `-- /absolute/path/to/current.glb` to export).
