# M1 B1 production integration — resume checkpoint

Updated 2026-10-16 12:17 Asia/Shanghai. Single developer, no parallel agents.

## Durable baseline
- Branch: `feat/villa-m1-full-structure-20261016`.
- B1 implementation commit: `e90229c8d201d64acb9ccb5485adc95d8805826d`.
- 175/0 independent structural checks twice; Python 8/0. These are NOT production integration results.
- Next gate: `tests/villa_b1/verify_basement_production.tscn` using real Player, MovingBuddy, Door and imported villa assets; 46 routes both ways.
- No production test result yet. Do not treat downloading resources or parsing wrappers as a pass.
- Notion: https://app.notion.com/p/f1babd9add504831a9d6a63239d4df61

## Current recovery procedure
Private repository files can be acquired through GitHub MCP `get_file_contents` directory listings with `fields=[path,type,download_url]`, pinned to a commit. Download exact returned URLs immediately; never log, commit or reuse expired authentication query strings. No need to clone with missing credentials.

Local disposable resource staging was `/data/cqb-runtime`; prior authored checkpoint `/data/cqb-b1`; independent fixture `/data/b1-fixture`. Do not push a partial resource tree over the repository. Fetch only missing dependencies, then use the actual project autoload configuration and Godot 4.7.2.

Already downloaded at checkpoint: scripts player/core/ai/world, living assets. Service/batch1 assets, weapons, props and root level definitions were being downloaded. Still inspect/fetch original tests/villa_m1, data/levels/villa_rooms/batch1.json and exact transitive dependencies. Rebuild import cache rather than saving .godot.

Official Linux engine used: Godot 4.7.2 stable `ed1daf0bf`. Run import before production scene. Record completion marker, checks/failures, script errors and exit status; preserve failed logs, fix root causes, do not weaken assertions to call a pass.

## Scope constraints
Keep base M1/main menu untouched. B1 overlay opens generated west study and west yard floors only, preserving imported living/service art. No fine art or combat completion claims. After a completed production gate, checkpoint code + logs + updated plan + Notion. User warns sandbox may reset at 80 minutes; checkpoint early and repeatedly. At this checkpoint sandbox uptime was about 41 minutes.
