# Reference operator pass 3 · review checkpoint

**Status: WIP review checkpoint; do not merge or replace the production character.**

This pass replaces the visibly floating cone-like collar with a stand collar whose 236-point base matches the real welded shirt neck boundary. It also rebuilds the removable face covering over a smooth cloth support profile, replaces marker-like brows with fine irregular strands, and shortens/rebuilds both shoulder pads against the shirt surface. The helmet shell remains; goggles and complex helmet attachments remain omitted as requested.

Actual offline Cycles renders are in `renders/`: three-quarter, head, back, and a bare-face inspection view. They are review evidence, not concept art and not Godot screenshots.

## Measured checks

- Exact original skeleton contract: 164 joints; 825 checks, 0 failed; original inverse-bind bytes and 9 source clips restored.
- Exported candidate: 313,010 triangles; 165,902 split vertices; 0 unweighted; 0 non-finite position components; max joint index 163; max weight-sum error 2.0862e-7.
- Offline source-clip smoke: all 9 available clips sampled at 3 frames each with finite bounds. `lean` and `weapon_pickup` clips are not present in the source set.
- Rest-pose fit audit: collar-to-shirt max boundary gap 9.31e-10 m; front mask clearance minimum 0.00368 m; shoulder-pad nearest-surface gap max 0.00785 m.

## Still not accepted

No Godot 4.7.2 gameplay run was performed. This checkpoint does not certify weapon alignment, garment/equipment self-intersection, wall/floor penetration, hit attachment compatibility, LOD/draw-call budget, RTX4060 performance, or portrait identity likeness. The original `verify804/3` failure remains unresolved and was not rerun.
