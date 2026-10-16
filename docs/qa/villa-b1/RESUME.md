# M1 B1 production integration — resume checkpoint

Updated 2026-10-16 12:17 Asia/Shanghai. Single developer, no parallel agents.

## Durable baseline
- Branch: `feat/villa-m1-full-structure-20261016`.
- B1 implementation commit: `e90229c8d201d64acb9ccb5485adc95d8805826d`.
- 175/0 independent structural checks twice; Python 8/0. These are NOT production integration results.
- Next gate: `tests/villa_b1/verify_basement_production.tscn` using real Player, MovingBuddy, Door and imported villa assets; 46 routes both ways.
- Production suite now passed twice: 748/0 each, 92 Player + 184 Buddy walks. Preview smoke 10/0, dynamic Door API + Player 32 cases / 194/0. See README and run5/run6 logs. Next: simultaneous actor/companion passage, dynamic AI doors, then combat slice.
- Notion: https://app.notion.com/p/f1babd9add504831a9d6a63239d4df61

## Current recovery procedure
Private repository files can be acquired through GitHub MCP `get_file_contents` directory listings with `fields=[path,type,download_url]`, pinned to a commit. Download exact returned URLs immediately; never log, commit or reuse expired authentication query strings. No need to clone with missing credentials.

Local disposable resource staging was `/data/cqb-runtime`; prior authored checkpoint `/data/cqb-b1`; independent fixture `/data/b1-fixture`. Do not push a partial resource tree over the repository. Fetch only missing dependencies, then use the actual project autoload configuration and Godot 4.7.2.

Already downloaded at checkpoint: scripts player/core/ai/world, living assets. Service/batch1 assets, weapons, props and root level definitions were being downloaded. Still inspect/fetch original tests/villa_m1, data/levels/villa_rooms/batch1.json and exact transitive dependencies. Rebuild import cache rather than saving .godot.

Official Linux engine used: Godot 4.7.2 stable `ed1daf0bf`. Run import before production scene. Record completion marker, checks/failures, script errors and exit status; preserve failed logs, fix root causes, do not weaken assertions to call a pass.

## Scope constraints
Keep base M1/main menu untouched. B1 overlay opens generated west study and west yard floors only, preserving imported living/service art. No fine art or combat completion claims. After a completed production gate, checkpoint code + logs + updated plan + Notion. User warns sandbox may reset at 80 minutes; checkpoint early and repeatedly. At this checkpoint sandbox uptime was about 41 minutes.

Latest dependency staging is ready for actual dev preview and production tests. Import using the explicit dev scene to avoid requiring the untouched main-menu scene in this partial checkout. Tests use actual map/actor files and autoloads, not structural mock doors. The waypoint Y projection fix is harness-only; map and motors unchanged. Sandbox uptime around 52 minutes at this checkpoint. Short fast audio tests have recorded shutdown warnings; do not call all logs warning-free.

## Latest unresolved gate
`verify_basement_shared_passage.tscn`: 26 cases / 94 checks / 26 failed, exit26. All endpoints and bounded motor/no-recovery assertions passed; every case violates capsule separation. Keep this red. Existing Player and Buddy layer2/mask1|4|8 do not collide with each other, and Player has no navigation obstacle/agent. Do not mistake endpoint success for reliable yielding. No global actor code or geometry changed. Next design/implement a real M1 passage policy, not test-only avoidance; global motor changes require broader game regression. Logs run1/run2 and exact capsule metric are in QA README.
