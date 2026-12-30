# Bedding: physically sized, straight woven panels

The spherical UV parameterization on the raised mattress, duvet, turned-down edge and two pillows pulled the fabric into fans around their poles. The bed now uses planar charts at a common 24 cm tile size in cloth space. Each triangle chooses one dominant plane; side panels turn at an edge instead of stretching the top weave around the whole pillow. The existing seeded color, roughness and normal maps remain. [Godot ArrayMesh](https://docs.godotengine.org/en/stable/classes/class_arraymesh.html#class-arraymesh-method-regen-normal-maps) regenerates tangents so the normal texture follows the new weave.

All five meshes retain their original positions (within 2 µm in the test), layout and silhouette. Matching panels share the resulting geometry but not their seeded fabric material. The bed remains at 1,945 triangles; the bed runner keeps its own mapping.

Native validation in a Godot 4.7.2 isolated furniture fixture: 32 checks over two seeded beds. On the five surfaces, measured UV-projected area / physical area, after correcting texture scale, ranges from **0.715 to 1.002** (previously 0.0039 to 89.83). Thickness and sloping faces explain the small remaining projection loss. All tested top triangles follow the same X/Z fabric direction; tangent/normal pairs and shared-mesh identity also checked. Related checks covered the runner, books, picture frame, notebook and mug. No full-map, GPU or Windows validation claimed.

![Identical fixed camera, CPU studio. Parent left; straight bedding weave right.](bed-linen-weave-preview.jpg)

Run `godot --headless --path . -s res://tests/props/test_bed_linen_uv.gd`. Preview uses the native bed export and the existing `tools/art/render_bed_throw.py` camera/lights.
