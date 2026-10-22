# Reference operator pass 6 · collar redesign after rejected pass 5

**Status: WIP review checkpoint; do not merge or replace the production character.**

Pass 5's collar correction was rejected: projecting the closed collar directly to the outer head/neck surface avoided penetration numerically but visibly distorted the collar. That approach has been removed rather than patched.

Pass 6 rebuilds the collar as a clean, low, open-front tactical stand collar:

- Previous distorted collar and all pass-4 zipper objects removed.
- New collar height: 30 mm.
- Open-front angle: 44.12°; measured bottom/top opening widths: 53.24/63.36 mm.
- Smooth measured neck contour with 6.51–7.31 mm radial clearance.
- Short center zipper sits on the shirt below the open collar; minimum measured head clearance: 21.35 mm.
- Dedicated front, left three-quarter, right three-quarter, and full-body inspection renders generated.

## Self-check results

- No old closed-collar object remains.
- No non-manifold edges or degenerate faces.
- Maximum adjacent contour-radius step: 2.08 mm; no spiky projection artifact.
- Mirror difference: mean 3.35e-8 m, max 2.66e-7 m.
- Exact original skeleton contract: 164 joints; 825 checks, 0 failed.
- Exported candidate: 316,190 triangles; 167,940 split vertices; 0 unweighted; 0 non-finite position components; max joint index 163; max weight-sum error 2.0862e-7.
- All 9 available source clips sampled at 3 frames each with finite bounds.

## Remaining limits

No Godot 4.7.2 gameplay or ragdoll run was performed. These checks do not certify dynamic clipping, weapon alignment, hit attachments, LOD/draw-call budget, target-hardware performance, portrait likeness, or final producer approval.
