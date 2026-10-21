# Reference operator pass 4 · requested revision checkpoint

**Status: WIP review checkpoint; do not merge or replace the production character.**

Changes requested by the producer and implemented in the actual Blender mesh:

1. Scaled and lowered the retained helmet shell and all retained rigid trim/mount blanks around the head; added a restrained inner brow pad.
2. Removed the face covering and all helmet retention/chin straps.
3. Added a collar zipper with two tapes, ten alternating teeth, top stop, slider, and pull.
4. Compressed all existing boot bodies and details into short ankle boots; added a new ankle collar and top stitch.
5. Polished helmet/cloth/webbing/leather/rubber/metal material separation and added restrained carrier-edge seams.

Actual offline Cycles review renders are in `renders/`: three-quarter, head, back, and a dedicated boot close-up.

## Measured checks

- Helmet radial clearance from head: minimum 0.01131 m, fifth percentile 0.01511 m, median 0.02440 m.
- Maximum boot geometry height: 0.16070 m.
- Mask objects: 0. Helmet strap/chin-buckle objects: 0. Zipper objects: 15.
- Exact original skeleton contract: 164 joints; 825 checks, 0 failed; original inverse-bind bytes and 9 source clips restored.
- Exported candidate: 311,894 triangles; 165,570 split vertices; 0 unweighted; 0 non-finite position components; max joint index 163; max weight-sum error 2.0862e-7.
- All 9 available source clips sampled at 3 frames each with finite bounds.

## Still not accepted

No Godot 4.7.2 ragdoll or gameplay run was performed. The short-boot change reduces the likely ankle/calf overlap but does not certify dynamic ragdoll clipping. Weapon alignment, wall/floor penetration, hit attachments, LOD/draw-call budget, target-hardware performance, portrait likeness, and final visual approval remain pending. The original `verify804/3` failure remains unresolved and was not rerun.
