# Bed runner: cloth over the coverlet, not inside it

The warm woven runner was a rotated curtain plane buried up to 69.8 mm below the duvet. It now follows the **actual triangulated quilt**: clip a foot-end band from the top surface, split it along three shallow creases, and lift it by a few millimetres. Corners conform to the rounded edge; the original seeded textile material is kept. Its front faces and normals point above the bed, and flat cloth-space UVs preserve a continuous weave.

The decor is static: no physics, cloth solver, added per-frame work, lights or extra nodes. The entire bed has 1,945 triangles (parent 1,896; catalog budget 2,190). All other bed pieces and sizes remain unchanged.

![Before and after: native GLB, fixed Blender CPU lighting](woven-bed-throw-preview.jpg)

Godot 4.7.2 factory fixture, two seeds: for each bed, all 607 sampled points inside the new cloth have coverlet directly underneath; measured separation 2.53–8.77 mm. In the parent none of the sampled points had the required clearance. Dedicated geometry checks: 16/16, including top-facing winding, normals, folds, and prop budget. Related factory suites for the desk, vase, picture frame, books and plate stack passed. Preview is not a live game screenshot; no Windows or full-map rendering test.

Run `godot --headless --path . -s res://tests/props/test_bed_throw.gd`.
