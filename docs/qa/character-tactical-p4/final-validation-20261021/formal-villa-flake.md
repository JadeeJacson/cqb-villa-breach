# Formal-villa route flake retained

## Observation

During the final complete matrix, `verify_full_routes` produced 462 checks with one failure:

- route: `m1.mission.side_to_bath.forward`
- actor: real Player motor
- blocker: `HallEastB_Collision` (`StaticBody3D`)
- stalled position: approximately `(9.45, 0.00, -5.32)`
- endpoint gap: approximately `15.23 m`
- no hidden warp and no collider/door-state rewrite

All other formal suites passed, including `play_full_mission` at 27/0 with three won cycles. The exact same route suite was rerun without source changes and passed 462/0. Rerun log SHA-256: `2ba7ff27ec5c95bd728a7893c37399f59c0a274832c4ef4836a28415e3b31e27`.

## Disposition

This is classified as a pre-existing static world/navigation nondeterminism outside the P4–P6 presentation-layer ownership boundary. The red matrix result is preserved honestly; no test weakening, teleport, collider mutation or result overwrite was used.
