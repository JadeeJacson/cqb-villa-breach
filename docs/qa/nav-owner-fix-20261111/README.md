# 电视台正式开局 `wrong_nav_owner` 缺陷 · 定位与修复（2026-11-11）

状态：**已修复并三重验证**。提交 `6a758735`（`scripts/world/site/site_level.gd`，单文件 +15/−1 行）。
本报告只记一次真实缺陷，不是验收结论；四档难度的分离度另见
[`../p2-reverify-20261111/README.md`](../p2-reverify-20261111/README.md)。

## 1 现象

P2 大样本验收（每图每档 20 局）里，留出图电视台（id 5）的局全部
`done=false`、`match_score=-500`：

```
[TVSTATION] fit_fail id=start.player problem=wrong_nav_owner at=(0.6, 0.0, 28.0) hits=[]
ERROR: Mission build failed: wrong_nav_owner: start.player
[TOUR-ROUND-FAIL] scene not ready mission=5
```

`hits=[]` 说明胶囊占位检查通过，失败只发生在
`tv_station_mission_builder.gd:33` 的导航归属判定。失败局墙钟约 **682.9 秒**
（不是打完一局，是 driver 的 `wait_scene()` 帧/墙双预算耗尽）。

两个已排除的猜测：

- **不是 8 并行争用**：`--parallel 1` 单进程独占同样稳定复现。
- **不是地图几何缺陷**：`tv_station_smoke`（独立场景 `site_tv_launch_smoke.tscn`）
  全锚点 `fit` 与可达性 11 项全绿；`map_audit --audit-maps 5` 的 87 条候选里
  `navfit` 全部 `硬堵 0`。差异只在「是否经正式 `main.tscn` 开局」。

## 2 诊断证据（RID 对照）

临时在 `fit_error` 里挂了一个 `CQB_DIAG_NAV` 环境变量控制的打印块，用
**真实锦标赛开局**取数；诊断完成后该打印块已完整移除（`git status` 归零）。
复现命令见 §6。

| 量 | 修复前 | 修复后 |
|---|---|---|
| `s.nav_region.get_rid()`（expected） | `RID(270582939648)` | 同 |
| `map_get_closest_point_owner(map, at)` | **`RID(0)`** | **`RID(270582939648)`** = expected |
| `map_get_closest_point(map, at)` | **`(0, 0, 0)`**（塌到原点） | `(0.6, 0.1, 28.0)`（真实导航面） |
| `map_get_regions(map)` | `[RID(270582939648)]`（只有一个 region） | 同 |
| `map_get_iteration_id(map)` | `1` | `2` |
| `map_is_active(map)` | `true` | `true` |
| `/root/Main/TvStation/NavRegion` 多边形数 | `791` | `791` |

**决定性事实**：地图上没有第二个 region 抢占，region 自己也已经有 791 个多边形，
但最近点查询返回原点、owner 是空 RID。也就是**烘焙出的 `NavigationMesh` 资源
已经就绪，但它还没被提交成 server 端可查询的图**。

## 3 根因

`scripts/world/site/site_level.gd:wait_nav_ready()` 旧版只验证三条资源层信号：

```gdscript
map_get_iteration_id(map) > iter0
and not map_get_regions(map).is_empty()
and nav_region.navigation_mesh.get_polygon_count() > 0
```

满足后再 `settle_frames=4` 物理帧就返回 `true`，而函数头注释承诺的是
「调用方随后必须 await wait_nav_ready() 再做路径查询」——**契约没有兑现**。
正式 `main.tscn` 开局（`--fixed-fps 60` + 更大的装配负载）下，`bake_finished`
排队的 region setter 还没到达 server 就被放行，于是 `fit_error` 查到一个空图。
独立冒烟场景负载小，4 帧内侥幸同步完成，所以一直没暴露。这是**时序竞态**。

仓库里其实早有解法：`scripts/world/legacy_navigation_ready.gd` 的文件头写着
「A baked NavigationMesh resource is not necessarily a committed server graph」，
`LevelSampleBuilder.navigation_status().queryable` 用 region 首个多边形重心做
`map_get_closest_point_owner` 对照，证明「本 region 拥有查询所有权」。
教学楼的 `Nav.bake()`、`main.gd` 的 legacy 路径、`wait_queryable()` 都走了这套判据；
**只有电视台用的 `SiteLevel.bake_nav()/wait_nav_ready()` 这条新切片路径漏了**。

## 4 修复

在 `SiteLevel.wait_nav_ready()` 的资源层条件满足后追加：

```gdscript
NavigationServer3D.map_force_update(map)
var st: Dictionary = SampleBuilder.navigation_status(nav_region)
if not bool(st.get("queryable", false)):
    continue
```

`SampleBuilder` 本就是该文件既有的 preload（`configure_navigation_region` 在用），
**没有新增依赖、没有改 `fit_error` 判据、没有改任何难度/适应度口径**；
超时仍 `push_error` 并返回 `false`，fail-closed 不变。
教学楼走 `Nav.bake()` 的口径与此一致。

## 5 验证（三重）

| # | 验证 | 结果 |
|---|---|---|
| 1 | 单进程正式开局 `tv_station_s990100_r0_elite` | 修复前 `done=false` / 682.9s；修复后 `done=True winner=attack` / **43.3s**，全锚点 fit 通过 |
| 2 | `tv_station_smoke` + `classroom_smoke` | 各 **11 项全绿**，0 失败 / 0 引擎错误 |
| 3 | 默认六件套 | **379 项全绿**；`compile/ui/foundation/mission_launch/import` 五套日志 SHA256 与修复前四次基线**逐字相同**（两个 smoke 日志四次基线各不相同，含耗时字段，属固有非确定性，非本次改动引起） |

影响面：`SiteLevel` 只被电视台 builder 与 `tests/site_tv_build_smoke.gd` 使用，
别墅 / 北仓 / 商场三张训练图不走这条路径，已完成的 120 局训练图结果不受影响。

## 6 复现命令

```bash
cd cqb-villa-breach
# 正式 main.tscn 开局（关键；独立冒烟场景不复现）
python tools/telemetry/run_tournament.py \
  --godot F:/Dev/Projects/game-lab/engines/godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe \
  --out <工程外的输出目录> --def-profile elite --maps 5 --seeds 990100 \
  --routes 0 --parallel 1 --frames 9000 --timeout 600
# 三重验证
python tests/run_regression.py --godot <同上> --output <工程外的输出目录>
```

## 7 结论边界

- 这个缺陷**只解释「留出图验收无法评估」**，不解释四档难度分离度不足。
  训练图 120 局在修复前后都是完整可评估的，elite 三图均不如 rookie 的结论不变。
- 修复后仍需重跑留出图 40 局才能给出四图交换比；结果见
  [`../p2-reverify-20261111/README.md`](../p2-reverify-20261111/README.md)。
- 完整进化（不含留出图）与四档是否摘掉 `experimental` 是两件事，不要混为一谈。
