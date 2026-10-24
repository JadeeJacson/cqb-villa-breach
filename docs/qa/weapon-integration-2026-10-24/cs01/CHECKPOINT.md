# CS01 integration checkpoint — NOT final acceptance

Godot 4.7.2.stable.official.ed1daf0bf; official archive SHA512 verified. Latest main inspected: 6c296ae13b35400ec4cbefc36452c12fbab6bb71.

- Recovered actual model modules, shared SQ01/SQ02 scenes and production loaders through authenticated GitHub MCP. This is a bounded source snapshot, not a complete git checkout.
- Fixed destructive optic replacement: validate socket and stage a real replacement before deleting the previous sight. Missing socket/resource cannot silently remove the usable attachment.
- Identical final negative test: baseline 12 checks / 3 failures -> fixed 12 / 0. Both gun families included in that isolated run; these counts are not full-game tests. Earlier exploratory logs used a conditional transform check (11 vs 12) and were replaced by the fixed-coverage pair, not used as the final comparison.
- Command for this branch: `godot --headless --path . --script tests/verify_optic_transaction.gd -- cs01`. Other candidate family is only needed when explicitly selected.
- BR01 actual Godot import/attachments original test: 43 / 0, including both real shared optics.
- CS01 asset test requires the genuine convenience GLB from the documented Blender rebuild. This checkpoint rebuilt it with Blender 4.5.4; result and failures are in cs01-final.log on the CS01 branch. The test now writes to isolated user storage and fails cleanly on missing GLB/report output rather than hanging after a null FileAccess error.
- Blender 4.5.4 LTS obtained from RWTH Blender release mirror, archive verified with release SHA256 manifest.

Still WIP: latest-main multi-slot Director reconciliation, BR01 FPS actions, full-game compile/UI/verify/ops/buddy and formal-level lifecycle/ballistics, third-person/drop, LOD/UV, target GPU/Windows/manual acceptance. No full-game or FPS-performance claim; do not merge as a finished feature based on this checkpoint. Terminal device authorization is pending; MCP normal source read/write remains usable.

Source hashes:
- `scripts/weapons/labs/cs01_candidate_asset.gd` SHA256 `190c6f6518493c8e8a76868d08de7dfaef61e5ea2f374a4ddd4e51f8cffa4991`
- `tests/verify_optic_transaction.gd` SHA256 `f84400929635933c6cfc85fe52a4beaaec8665b00c499ee1d705c0304e95af88`
- `tests/test_cs01_asset.gd` SHA256 `e0d4fac4d271acf8798c34659e69d5109a839f79b1043ff2baa3a8b475339723`
