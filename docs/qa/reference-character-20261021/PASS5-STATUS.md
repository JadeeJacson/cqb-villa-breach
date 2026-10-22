# Reference operator pass 5 · visible-defect correction checkpoint

**Status: WIP review checkpoint; do not merge or replace the production character.**

Corrections requested by the producer:

1. Removed the horizontal black brow line. It was the pass-4 inner helmet brow-pad object; the object is now absent.
2. Flared the front stand collar and then projected every relevant front collar vertex outside the actual head/neck surface. Zipper hardware moved with the corrected collar.
3. Added olive cloth ankle transition cuffs between each short boot and trouser leg, with top and boot-edge seams. Each cuff overlaps both adjoining meshes vertically.

Actual offline Cycles renders are in `renders/`: three-quarter, head/collar close-up, and boot/ankle close-up.

## Measured checks

- Remaining pass-4 brow-pad objects: 0.
- Collar front clearance: minimum 0.00600 m across 528 measured samples.
- Boot/cuff vertical overlap: 0.01570 m.
- Cuff/trouser vertical overlap: 0.07316 m.
- Exact original skeleton contract: 164 joints; 825 checks, 0 failed.
- Exported candidate: 319,510 triangles; 169,721 split vertices; 0 unweighted; 0 non-finite position components; max joint index 163; max weight-sum error 2.0862e-7.
- All 9 available source clips sampled at 3 frames each with finite bounds.

## Still not accepted

No Godot 4.7.2 ragdoll or gameplay run was performed. Static overlap and clearance measurements do not certify dynamic clipping, weapon alignment, wall/floor penetration, hit attachments, LOD/draw-call budget, target-hardware performance, portrait likeness, or final visual approval. The original `verify804/3` failure remains unresolved and was not rerun.
