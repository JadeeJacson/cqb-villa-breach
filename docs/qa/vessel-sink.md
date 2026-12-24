# Hotel vanity: a glazed basin and a supported guest towel

![Native GLB exports, fixed CPU lighting: before and after](vessel-sink-preview.jpg)

The original vessel generator emitted its triangles away from the supplied normals and added a redundant seam strip. With the same porcelain material and lights, the front surfaces shaded almost black. The original tap and handles sat inside the vessel, while the towel intersected the cabinet.

The factory now uses the existing clockwise lathe mode with balanced lip normals and meridian-length UVs. The original outer silhouette is unchanged. A small flat land carries a chrome stopper at the bottom. The mixer and both controls stand on the marble deck clear of the vessel, and the spout reaches above the bowl. A folded guest towel hangs over a supported side rail. Nothing is animated, and no collision, material generator or gameplay behavior changed.

**Reproduction:** run Godot 4.7.2 headlessly with `-s tests/props/test_vessel_sink.gd`. Three vanity widths (0.72, 0.92 and 1.16 m) are checked using the actual factory. Rays test six bowl sections and five towel contact points per width. The final fixture passed 60 checks; the parent failed 42 of 48 checks evaluated (the rail was absent). Whole prop: 694 to 692 triangles, below the catalog limit of 800. The tub, open vase, nested plates and console shelves suites added 174 passing checks. These are isolated native prop tests, not a full map or Windows run.

The comparison uses Godot GLB exports rendered offline in Blender Cycles CPU. Each side uses the same camera, lighting, seed and exposure; this is not an in-game screenshot. To reproduce the comparison views, pass a directory containing parent.glb and current.glb and an output directory to tools/art/render_vessel_sink.py after Blender's -- separator.
