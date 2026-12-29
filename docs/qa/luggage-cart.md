# Brass bell cart

![Parent and current native GLBs under fixed CPU studio lighting](luggage-cart-preview.jpg)

A solid lid used to span the whole luggage trolley with an extra metal bar floating above it. Each wheel stopped well below the deck, with no fork joining the two. The existing carpet platform, straps and checked-in suitcase are unchanged. The two brass bows share a closed eight-sided sweep; bent shoulders meet a single fore-aft center brace. The ends of that brace are buried in the two rails, so their caps are omitted. Shared tire meshes reach the floor, and a pair of side fork plates connects each caster axle to the deck. No wheel simulation, collision or per-frame behavior was added.

**Budget:** the native factory recursively counted 1,088 parent vs 1,256 new triangles, including the suitcase, within the separate 1,260-triangle luggage-cart limit. This is an art tradeoff, not a performance claim.

**Verification:** Godot 4.7.2 headless, isolated native factory. Run `-s tests/props/test_luggage_cart_hoops.gd`. Twelve downward rays distinguish an open trolley from a metal lid; side and floor rays check the casters. The rail mesh is checked for matching normals, watertight cap/seam edges and nonzero triangles. The parent failed 21 of 22 evaluated checks. Final 26/26, plus 243 existing factory checks (tub, wash basin, desk, media console, photo frame). No full-game or Windows run.

For the reproducible offline visual compare, pass a directory containing parent.glb and current.glb and an output directory to tools/art/render_luggage_cart.py after Blender's -- separator.
