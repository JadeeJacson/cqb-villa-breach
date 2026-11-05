# destruction_pilot（R19 移植试点，WIP 未验收）

collapse 倒塌系统从 destruction-spike 移植进游戏仓的试点，全量隔离
在本目录内，游戏既有系统零改动（唯一外部引用是只读订阅
`EventBus.explosion`）。分支 `feat/destruction-pilot`，不合 main、
不推送，正式集成待另行裁决（待办见 destruction-spike
docs/destruction_game_design.md §6.12）。

## 构成

- `collapse/` + `frame_solver.gd`：spike 五模块及支撑件逐字拷贝
  （structure_graph / load_monitor / failure_rules / body_manager /
  damage_gradient + collapse_body / bond_graph / penetration_audit /
  dust_fx）。
- `tower_driver.gd`：spike `scripts/tower5.gd` 的适配拷贝。适配点：
  ①全部 preload 与 data 路径改指本目录；②新增 `cfg_use_eventbus`
  与 `apply_external_blast(pos)`——订阅游戏 `EventBus.explosion`
  作为损伤入口（半径杀柱+半径选墙+同一判定/武装下游），内置
  `T_BLAST` 自爆在该模式下关闭；③爆点冲量沿 spike 既有路径。
- `data/`：collapse_params.json / materials.json / profiles /
  tower_coarse.json（标准版口径：粗粒度 × tough）。
- `tools/gen_pilot_tower.py`：建筑生成器（spike gen_tower_intact
  拷贝，出处留档；在本目录下以 `--out data/tower_coarse.json`
  口径运行可复现已入库数据）。
- `scenes/pilot_tower.tscn` + `pilot_run.gd` / `scenes/pilot_run.tscn`：
  试点运行器（bench/capture 两模式；capture 经 EventBus 在
  tick 240 发与 spike run=a 同位爆炸，做同构对照）。
- `breach/`：CQB 档面板开洞原型（§4.3 定档）：`breach_wall.gd`
  （1m 面板+键账+承重锁定，整栋判定关闭）与 `breach_run.gd`
  （bench/hash/capture/diag 四模式验收运行器）。

## 跑法（沙箱口径）

```
godot --headless --path . res://scripts/destruction_pilot/scenes/pilot_run.tscn -- mode=bench
godot --headless --path . res://scripts/destruction_pilot/breach/breach_run.tscn -- mode=bench
godot --headless --path . res://scripts/destruction_pilot/breach/breach_run.tscn -- mode=hash
```

性能数字均为沙箱软渲染/共享 CPU 口径，实机帧率须在用户机器复核。
