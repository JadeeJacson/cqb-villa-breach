# Whole-villa screening review — not acceptance

388 original full-scene Forward+ PNGs reviewed in 28 labeled contact sheets: 37 regions ×4 =148; 30 doors ×2 sides ×4 =240. 640×360, single frame: coarse defect screening, NOT final model/lighting approval. Every individual check maps to its image SHA256 and observed limitation in screening-review.json. 388 visual checks are blocked, not passed; 92 original physical route checks remain passed only in their original scope. Ledger gate deliberately remains exit 1. No topology/identity rows removed.

## Positive local observations (not whole-scene approval)
Final 24 separate 960×540 images, all manually viewed: bed seams are subdued and follow nonplanar covers; continuous bottle shoulders read better; shelf/upright coplanar stripe no longer visible at same close camera; ceramic tank rounded with glazed response, tapered pedestal and seat rim visible in both baths. All 24 camera spheres clear. Production source fingerprint matches 4e691d1 exactly. Camera clearance is not Player reachability or visual-ray verification. Bath silhouette remains intentionally basic; no claim of full fixture modeling completion.

## Evidence defects versus product defects
- CAM-001 kitchen crouch intersects cabinet and mostly photographs it. Original batch therefore reports failed=true despite 388 saved PNGs. This is a capture failure, not 388 product failures.
- CAM-002 closet floor-only framing; CAM-003 storage rack occlusion; CAM-004 lightwell generic camera orientation; CAM-005 blank-wall/foreground-obstructed close/reverse views.
- CAM-006 arrival→lounge door from-side stand/crouch/reverse photographs stair side. CAM-007 west yard doors partly hidden behind guard. Neither is valid target evidence even when sphere check is clear.
- DOOR-001: head/hinge/lining still insufficient in many lower-leaf views; painted white reveals may be real jamb surfaces, not proven light leaks. Do not cover blindly or enlarge leaf/collision.

## Product / design investigation still open
- VIS-001: courtyard bench grain/window strip; wine bottle-label and wood shadow artifacts persist. Wine upright stripe was traced to overlapping shelf ends, not only depth bias: it persisted with all shadows disabled and disappeared after narrowing shelf width to inner upright faces. Production retains all shadows; .10/.20 bias and shadow-off captures are diagnostics only.
- VIS-002: front/rear/side finite platforms face black lower background. Read-only runtime garden diagnosis: 48 disconnected components removed, 78 retained; existing stone bounds only x[-10.8,-.4], z[-5.1,5.7], so garden fitting alone cannot explain missing context north/south/east outside these bounds. Procedural sky ground is deliberately near black. No proof of a single huge lost ground plane; don't restore invading walls or expand playable blueprint to hide void. Exterior boundary finish still not accepted.
- MDL-004: B1 descending flight sides / rails and upper guard intersections need actual close views and constrained repair. Existing B1 spec has horizontal guard boards at floor y .525; this is not a descending handrail.
- MDL-002/003: beds and ceramic locally improved, but cabinet dark faces/handles, architectural junctions and fixture completeness not signed off.
- VIS-003: living ceiling ring/floor grain; identify practical versus real geometric issue before changing production lighting.

## Scope and platform limits
Linux Godot4.7.2, Vulkan1.3 llvmpipe software Forward+, not Windows GPU or FPS evidence. No AI/task/dynamic-door/audio stability acceptance. Production remains three files at 4e691d1; 37 regions,30 doors,46 routes and original colliders/entry unchanged. Full-round candidate gate NOT met.

## Subsequent repair checkpoint (9607ce)

MDL004 along-slope rails locally repaired with two one-sided physical rails,12 posts;51/0 and original507/0+92 /255/0+28 regressions.9 final images reviewed. Exposed step-side UV and upper joints remain; no visual matrix rows promoted. Kitchen/closet/arrival door camera failures have19 successful supplemental captures at4e691; repeated/too-close/dark angles and remaining storage/guard obstruction require further captures. See STAIR-REPAIR.md; original screening notes preserve what was visible before repair.
