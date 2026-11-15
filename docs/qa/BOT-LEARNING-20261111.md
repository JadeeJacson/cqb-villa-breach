# Bot 学习验收总账（2026-11-11：进化 × 重验 × 导航修复 × 几何审计）

> 2026-11-15 物理归并，**内容零丢失**：各文档原文逐字保留，按主题分章。五目录 README 归并；各目录 log/json 证据留原处。保留"160 局版取代 143 局版"作废关系。
> 原文件名以章节标题标注，旧引用对应本卷同名章节锚点。

## 目录

- [README](#readme)
- [README](#readme)
- [README](#readme)
- [README](#readme)
- [README](#readme)

---

<a id="readme"></a>

## README（原 docs\qa\acceptance-20261111\README.md）

# 接手后第一轮 · 最终验证汇总（2026-11-11）

本页是 2026-11-11 第二轮工作的**验证总账**：修了什么、跑了什么、哪些结论不能冒充通过。
各专项明细见同目录其它 `*-20261111/` 报告。

## 1 本轮修掉的两个真实缺陷

| # | 缺陷 | 性质 | 修复 | 明细 |
|---|---|---|---|---|
| 1 | 电视台正式 `main.tscn` 开局 `wrong_nav_owner` → 建图失败 / `done=false` / 682.9s | **时序竞态**：烘焙资源已就绪但 server graph 未提交，`map_get_closest_point_owner` 返回 `RID(0)` | `site_level.gd:wait_nav_ready()` 追加 `navigation_status().queryable` 闸门（`6a758735`，单文件 +15/−1） | [`../nav-owner-fix-20261111/README.md`](../nav-owner-fix-20261111/README.md) |
| 2 | 全量回归里 `m870_fps_arms` 的 `J inspect input reaches director` 恒失败 | **存量测试缺陷**：P4-2 F2 把检视改成 `inspect_weapon` action（`weapon_manager.gd` 绑定 `physical_keycode=KEY_I`），测试仍硬编码旧 `KEY_J` | 照 `verify_fps_knife_director.gd:42` 先例改用 `InputEventAction` + 注册 action | 本页 §3 |

两者都与地图几何、难度档案无关；**没有放宽任何验收判据**。

## 2 门禁证据

| 验证 | 结果 |
|---|---|
| 默认六件套（含两张 WIP 冒烟） | **379 项全绿**，0 失败 / 0 引擎错误；`import/compile/ui/foundation/mission_launch` 五套日志 SHA256 与修复前四次基线**逐字相同**（零漂移） |
| 独立 `tests/site_tv_build_smoke.tscn` | **22 项全绿**（`wait_nav_ready` 的第二调用方，不在回归 SPECS 里） |
| `m870_fps_arms` 单套件（修复后） | **1732 项全绿**，0 失败 / 0 引擎错误 |
| 全量 `--all` 81 套（首跑，修复前） | **80/81 套绿**，唯一红即 §1 缺陷 2；其余 80 套含 `fps_ak` 81127 项、`verify` 842 项、`ops` 255 项、`intimidation` 10 项全部通过 |
| 全量 `--all` 81 套（修复后重跑） | **PASS**：81/81 套全绿、累计 **133936 项检查**、0 失败 / 0 引擎错误 / 0 timeout（`m870_fps_arms` 1732/0；最慢套件 intimidation 399s / ops 185s / verify 112s）。账目 `_scratch/regress/all-final-20261111/summary.json` |

两个 smoke 日志的 SHA256 每次都不同（含耗时字段），是固有非确定性，不是改动引起；
零漂移结论只取前五套确定性日志，此前已有四次基线交叉验证。

## 3 存量缺陷 2 的完整口径

- 首跑全量时报 `[FAIL] J inspect input reaches director`，
  `M870_FPS_ARMS_DONE checks=1732 failed=1`，`exit_code=1`、引擎错误 0。
- 生产 `scripts/fps/shotgun/m870_fps_director.gd:93` 用
  `InputMap.has_action("inspect_weapon") and event.is_action_pressed("inspect_weapon")`；
  `scripts/weapons/weapon_manager.gd:154-158` 把该动作绑定为 **`physical_keycode = KEY_I`**。
  测试构造 `InputEventKey(keycode=KEY_J)`，动作不匹配 → `handle_input` 返回 false。
- 匕首测试 `verify_fps_knife_director.gd:42-44` 早已用
  `InputMap.add_action` + `InputEventAction` 处理同一改造，M870 测试没跟上。
- 修法只改测试的一处输入构造与断言名，验证「action 到达 director」这一契约，
  **不改生产输入、不改键位、不改状态机**；改后该套件 1732/0 全绿。

> 遗留语义债（如实标注，本轮未动）：同文件后面
> `I night vision is not consumed by inspect` 仍用 `InputEventKey(keycode=KEY_I)`，
> 因生产绑定的是 `physical_keycode`，这条断言目前是「假绿」。
> I 键到底归夜视还是检视属于玩法设计决策，不在本轮改动范围。

## 4 数据与实验（都不是验收通过）

| 实验 | 规模 | 结论 |
|---|---|---|
| 已合入四档 `elite` vs `baseline_v0` 验收 | **160 局**（四图 × 两档 × 20 局），修复缺陷后 160/160 完成 | **0/4 达线**，elite 四图全不如 rookie；四档维持 `experimental`。见 [`../p2-reverify-20261111/README.md`](../p2-reverify-20261111/README.md) |
| 完整 10 代进化 | **244 局** / 1.12 小时 | 最优 `g9i9`；gen5 复古赛在固定种子上明显优于 gen0，证明「只跑 2 代」是四档不达线的主因。见 [`../p2-evolution-20261111/README.md`](../p2-evolution-20261111/README.md) |
| 候选 `g9i9` vs `baseline_v0` 正式规模复验 | **160 局** | 四图差值全为正、留出图 **1.664 ≥ 1.3 达线**，商场 1.053 未达、另两图比值无定义 → **1/4 达线，仍不满足「四图全达线」** |
| 探索性 48 局 → 正式 160 局 | 6 局/图 → 20 局/图 | **6 局样本显著高估优势**（北仓 +20.96→+2.35、商场 1.182→1.053），小样本不得当验收结论 |

**四档档案一个字节都没改**，`GameState.profile_for_difficulty()` 与默认
`baseline_v0` 逐字不动；候选档案 `g9i9` 留在仓外 `_scratch/`，未写回
`data/telemetry/bot_profiles/`。

## 5 明确未完成 / 不冒充

1. **两张 WIP 图的 par 实机校准**：headless 只能复核导航距离，一局实际打多久必须真人跑。
2. **开洞几何本体**：R19 试点分支的 18 片面板墙 / 键账 / BFS 不在本机；
   `breach_wiring` 29 项绿只证明接线与出厂关闭零漂移，**不等于开洞玩法可玩**。
3. **规格原文**：`BOT_LEARNING_DESIGN.md` / `P2_EVOLUTION_REPORT.md` 仍在远程沙箱；
   9 个 unmapped 参数、四档派生规则、负均分图的达标判据都缺原文，不要凭推理补。
4. **四档转正**：需要四图全达线 + 另一段独立种子复验；本轮出现的更优候选也只到 1/4 达线。

## 6 工作区纪律

- 所有日志、进化产物、候选档案、验证脚本都在**工程外** `F:/Dev/Projects/game-lab/_scratch/`。
- 仓库只收报告、结构化账目、一处生产代码修复与一处测试修复。
- 四仓 `git status` 归零；改动**全部本地提交、未推送**。
- 根 `README.md` 不在任何 git 仓库（外层非 git），改动保留在磁盘。


---

<a id="readme"></a>

## README（原 docs\qa\nav-owner-fix-20261111\README.md）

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


---

<a id="readme"></a>

## README（原 docs\qa\p2-reverify-20261111\README.md）

# Bot 学习 P2 大样本重验（2026-11-11 · 160 局完整版）

> 结论：**四档难度继续维持 `experimental`，不作正式难度依据。**
> 修复电视台正式开局的建图缺陷后，160 局（四图 × 两档 × 20 局）**全部正常完成**；
> `elite` 在**四张图上全部不如** `rookie`，**0/4 达线**。原 11-07 裁决不变。
>
> 本文件取代同日早些时候的「143/160 阶段性」版本；那一版因建图缺陷把
> 留出图判为不可评估，现已作废。

## 1 「提速」的正确结论：是环境，不是算法

原账（`P2_EVOLUTION_REPORT.md`，本机缺失）记录单局墙钟 228–894 秒，据此把
种群 / 代数 / 验收规模一缩再缩。本轮在本机实测：

| 场景 | 单局墙钟 |
|---|---|
| 单进程独占（别墅 / 种子 101 / baseline_v0 / 15000 帧） | **41.2 秒** |
| 8 并行验收（160 局） | 中位数约 64 秒，最短 32.8 秒，最长 272.9 秒 |
| 修复后电视台留出图（8 并行，40 局） | 109–178 秒 |

本机 24 核 + 独显，沙箱是 Linux 软渲染。**瓶颈在环境，不在公式或协议**，
所以「工具层提速」不应改适应度口径、不应砍帧上限、不应提前终局——
那些都会改变被测对象。正确做法就是在本机跑、把并行度从 4 提到 8，
并把样本量恢复。本轮**没有修改任何进化 / 验收工具的判定逻辑**。

```powershell
cd F:\Dev\Projects\game-lab\cqb-villa-breach
python tools/telemetry/run_acceptance.py --godot <Godot 4.7.2 console> `
  --out F:\Dev\Projects\game-lab\_scratch\acceptance-20261111 `
  --per-map 20 --parallel 8 --timeout 1800
```

`run_job` 对 `done=true` 的局会跳过，缺陷修复后用同一 `--out` 断点续跑即可补齐，
无需重跑已完成的 120 局训练图。

## 2 结果（独立种子段 990xxx，与进化种子不重叠）

结构化账目见 [`acceptance-summary.json`](acceptance-summary.json)，
逐局结果在 `_scratch/acceptance-20261111/results/`。达标线：训练图交换比 ≥1.5、
电视台留出图 ≥1.3；`elite` 对 `baseline_v0`（即 rookie，`match_score` 守方视角）。

| 图 | elite 局数 / 完成 | elite 均分 | rookie 局数 / 完成 | rookie 均分 | 交换比 | 差值 | 判定 |
|---|---|---:|---|---:|---:|---:|---|
| 别墅（训练） | 20 / 20 | −52.87 | 20 / 20 | −32.19 | 无定义（rookie ≤0） | −20.68 | **未达线** |
| 北仓（训练） | 20 / 20 | −91.75 | 20 / 20 | −79.26 | 无定义 | −12.49 | **未达线** |
| 商场（训练，验收专用） | 20 / 20 | 45.16 | 20 / 20 | 47.66 | 0.948 | −2.50 | **未达线**（旧账 1.13 也红） |
| 电视台（留出） | 20 / 20 | 26.60 | 20 / 20 | 43.46 | **0.612** | −16.86 | **未达线**（线 1.3） |

**160/160 局 `done=true`、无 timeout、无建图失败。** 四张图上 elite 的均分
全部低于 rookie，方向一致；留出图从「不可评估」变成「明确不达线」，
是本次修复带来的唯一实质变化，且**没有翻转结论**。
`rookie` 均分 ≤0 时比值无定义，按 `run_acceptance.py` 口径改报差值，不伪造比值。

样本量从 6 局/图扩大到 20 局/图（3.3 倍）后分离度仍为负方向，
比 11-07 的 2 代 / 小样本结论更稳。

## 3 建图缺陷已定位并修复（不再是阻断项）

11-07 与同日早些时候的阶段性报告把留出图判为「因确定性建图缺陷不可评估」。
2026-11-11 本轮已查清并修复，提交 `6a758735`：

- 现象：`[TVSTATION] fit_fail id=start.player problem=wrong_nav_owner
  at=(0.6, 0.0, 28.0) hits=[]` → `Mission build failed` → `done=false`，
  单局约 682.9 秒；单进程独占也复现，`tv_station_smoke` 独立场景不复现。
- **根因（RID 对照实测，不是猜测）**：地图里只有 site 那一个 region（791 个多边形、
  `map active=true`），但 `map_get_closest_point_owner` 返回 `RID(0)`、
  最近点塌到原点。即**烘焙出的 `NavigationMesh` 资源已就绪，尚未提交成
  server 端可查询的图**。`SiteLevel.wait_nav_ready()` 旧版只验资源层三条信号，
  正式 `main.tscn` 开局负载大时提前放行——是时序竞态，不是地图几何缺陷。
  教学楼走 `Nav.bake()` 内含 queryable 判据，只有电视台这条新切片路径漏了。
- 修复：`wait_nav_ready()` 在资源层就绪后追加 `map_force_update()` +
  循环等 `LevelSampleBuilder.navigation_status(nav_region).queryable`，
  超时仍 fail-closed。单文件 +15/−1 行，未改 `fit_error` 判据与任何难度口径。
- 验证：正式开局单局 `done=True` / 43.3 秒；两张冒烟各 11 项全绿；
  默认六件套 379 项全绿且前四套日志 SHA256 与修复前四次基线逐字相同。
- 完整诊断证据与复现命令见
  [`../nav-owner-fix-20261111/README.md`](../nav-owner-fix-20261111/README.md)。

影响面：`SiteLevel` 只被电视台 builder 与 `tests/site_tv_build_smoke.gd` 使用，
别墅 / 北仓 / 商场三张训练图不走这条路径，120 局训练图结果在修复前后一致。

## 4 完整进化（同日另案）

本机首轮 **10 代 × 12 种群 × 2 局/个体 = 240 局**完整进化已于 2026-11-11 启动，
用于回答「四档不达线是否只是进化代数不够」。进化地图池按 v2 定标是
别墅 + 北仓（不含留出图），产物写在仓外 `_scratch/evolution-20261111/`，
**不会自动写回** `data/telemetry/bot_profiles/*.json`。

结果与判定见 [`../p2-evolution-20261111/README.md`](../p2-evolution-20261111/README.md)。
无论进化结果如何，**已合入的四档在本节所述 160 局验收下不达线**这一事实不变。

## 5 结论与后续

1. 四档 `rookie/veteran/elite/ace` 的 `status: experimental` **保留**；
   `GameState.profile_for_difficulty()` 的映射与注释不动，`baseline_v0` 不动。
2. 「按机制合入」不等于验收通过；不得用 379 项默认六件套绿、408 项组合回归绿
   或 160 局完成率冒充 P2 验收通过。
3. 摘掉 `experimental` 的条件仍然是：**四图全达线**，且用另一段独立种子复验。
   在此之前，任何关于难度、AI、导演的调参都缺少合格判据。
4. 后续按此顺序：看完整进化结论 → 若不达标则问题在方法 / 适应度地形本身，
   需要重新设计候选档案而不是继续加代数 → 再谈四档替换与验收。


---

<a id="readme"></a>

## README（原 docs\qa\p2-evolution-20261111\README.md）

# Bot 学习 P2 · 完整 10 代进化与候选档案验证（2026-11-11）

> **核心结论**：此前「四档不达线」的根因**不是进化方法无效，而是训练严重不足**。
> 本机跑满设计原案的 10 代后，最优档案 `g9i9` 在**正式规模 160 局**独立种子复验里
> 四图差值全部为正，与已合入的 `elite`（160 局验收 0/4 达线、四图全输）形成反转；
> 但严格按阈值**只有留出图电视台 1.664 ≥ 1.3 达线**，商场 1.053 < 1.5，
> 另两图因 rookie 均分 ≤0 比值无定义，**「四图全达线」仍未满足**。
> **四档继续维持 `experimental`**：被测对象 `g9i9` 是仓外候选档案，
> 既不是已合入的四档，也没有写回仓内；替换四档属于设计决策，不是本轮能自动收口的事。

结构化账目见 [`evolution-summary.json`](evolution-summary.json)，
逐局结果在 `_scratch/evolution-20261111/tournament/results/`。

## 1 为什么必须跑这一步

11-07 的 P2 裁决写的是「进化只跑完 **2 代**，样本不足以学出分离度」，
但沙箱单局 228–894 秒让 10 代看起来不可达；11-11 又发现电视台建图缺陷
（`docs/qa/nav-owner-fix-20261111/`），把完整进化列为前置阻塞。
本轮两件事都已解决：本机单局 41–64 秒，电视台开局缺陷已修（`6a758735`），
于是「代数不够」这个假设第一次可以被真正检验，而不是继续凭 2 代数据推断。

## 2 配置与规模

```powershell
python tools/telemetry/run_evolution.py --godot <Godot 4.7.2 console> `
  --work F:\Dev\Projects\game-lab\_scratch\evolution-20261111 `
  --gens 10 --pop 12 --parallel 8 --budget-hours 3 --frames 15000 --timeout 1800
```

| 项 | 值 |
|---|---|
| 代数 / 种群 | **10 代 / 12 个体**（设计原案口径） |
| 每代对局 | 每个个体 2 局（别墅 + 北仓，v2 定标；**留出图电视台不进地图池**） |
| 总对局 | **244 局**（240 训练 + gen5 复古赛 4 局） |
| 墙钟 | **1.12 小时**（8 并行，未触发 3 小时预算守卫） |
| 产物 | 仓外 `_scratch/evolution-20261111/profiles/`、`snapshots/`；**未写回** `data/telemetry/bot_profiles/` |

## 3 十代结果（**跨代不可直接比较**）

| 代 | 最优 | best fitness | median fitness | 行为标记 |
|---|---|---:|---:|---|
| 0 | `g0i7` | −14.44 | −84.64 | — |
| 1 | `g1i1` | −1.79 | −33.63 | — |
| 2 | `g2i9` | 7.43 | −21.21 | — |
| 3 | `g3i2` | 36.73 | −36.32 | — |
| 4 | `g4i9` | 8.39 | −21.42 | — |
| 5 | `g5i5` | −6.44 | −76.11 | — |
| 6 | `g6i5` | 9.45 | −67.46 | — |
| 7 | `g7i6` | 9.33 | −74.10 | — |
| 8 | `g8i2` | 8.13 | −84.54 | `engage_dist_out_of_band:0.00` |
| 9 | **`g9i9`** | **39.36** | −46.52 | — |

> **严谨性提醒**：`gen_match_plan(gen)` 每代换种子（`880000+gen*1000+...`）
> 与路线（`gen % 3`），适应度是「当代 2 局中位数」。
> 所以表里 best fitness 的起伏（−14.44 → 36.73 → −6.44 → 39.36）
> **不能读作单调收敛或退化**；唯一受控的跨代比较是 §4 的复古赛。
> median fitness 在 −84 ~ −21 之间大幅波动，也说明单代 2 局的噪声很大。

`gen8` 出现一条 `engage_dist_out_of_band:0.00` 行为标记，其余 9 代为空；
该标记没有阻断繁殖，但按 `behavior_check` 口径应当在后续选型时复核。

## 4 唯一可比口径：gen5 复古赛

脚本每 5 代用**固定种子**（`8850xx`，地图 0/1）让当代最优与 gen0 最优对打：

| 档案 | 别墅 | 北仓 |
|---|---:|---:|
| `g5i5`（gen5 最优） | **−10.57** | **−96.91** |
| `g0i7`（gen0 最优） | −81.63 | −100.58 |

在同一组种子上，5 代后的最优个体明显更强（别墅 +71.07，北仓 +3.67）。
**这是「继续进化确实能学到东西」的受控证据**，也反证了 11-07 只跑 2 代
就收敛出四档是过早的。

## 5 最优档案 `g9i9` · 独立种子探索性验证（48 局）

种子段 `991xxx`，与验收 `990xxx`、进化 `880xxx` 均不重叠；
四图 × 两档 × (3 种子 × 2 路线) = **6 局/图/档 = 48 局**。
档案从仓外 `profiles/` 经 `CQB_BOT_PROFILE_DIR` 加载（`bot_profile.gd` 有仓内回退，
`baseline_v0` 仍读仓内）。**样本量只有正式验收的 30%，是探索性口径，不是验收结论。**

| 图 | `g9i9` 均分 | rookie 均分 | 交换比 | 差值 | 达标线 |
|---|---:|---:|---:|---:|---:|
| 别墅 | −18.47 | −76.32 | 无定义（rookie ≤0） | **+57.85** | 1.5 |
| 北仓 | −61.07 | −82.03 | 无定义 | **+20.96** | 1.5 |
| 商场 | 55.94 | 47.34 | 1.182 | +8.60 | 1.5（未达） |
| 电视台（留出） | 53.65 | 31.16 | **1.722** | +22.49 | **1.3（达线）** |

**四图方向全部为正**，与 `elite` 在 160 局正式验收里四图全输
（见 [`../p2-reverify-20261111/README.md`](../p2-reverify-20261111/README.md)）形成反转。
留出图从未参与训练，却拿到最大的交换比，说明这不是对训练图的过拟合。

> **但 6 局/图会显著高估优势**：扩到 20 局/图后，北仓差值从 **+20.96 塌到 +2.35**、
> 商场交换比从 **1.182 降到 1.053**；只有别墅（+57.85 → +52.27）与
> 留出图（1.722 → 1.664）稳定。**不要把本节的探索性数字当验收结论**，以 §6 为准。

> **判据本身的缺陷**：达标线用「交换比」，但 `match_score` 可为负，
> 别墅 / 北仓的 rookie 均分 ≤0 时比值无定义。按 `run_acceptance.py` 口径
> 只能改报差值。**「四图全达线」在负均分图上没有可计算的比值判据**，
> 这一点需要在规格原文（`BOT_LEARNING_DESIGN.md`，本机缺失）里确认，
> 不要凭推理补一个阈值。

## 6 正式规模复验（160 局，定稿）

把同一候选扩到 **20 局/图/档 = 160 局**（同一 `--out` 断点续跑，只补 112 局），
口径与 `run_acceptance.py` 一致，被测对象仍是 `g9i9` 而非已合入四档。
结构化账目见 [`full-acceptance.json`](full-acceptance.json)。

| 图 | `g9i9` 均分 | rookie 均分 | 交换比 | 差值 | 达标线 | 判定 |
|---|---:|---:|---:|---:|---:|---|
| 别墅 | −5.14 | −57.41 | 无定义 | **+52.27** | 1.5 | 比值无定义 / 差值为正 |
| 北仓 | −72.95 | −75.30 | 无定义 | +2.35 | 1.5 | 比值无定义 / 差值为正 |
| 商场 | 54.18 | 51.44 | **1.053** | +2.74 | 1.5 | **FAIL**（未达线） |
| 电视台（留出） | 51.36 | 30.86 | **1.664** | +20.50 | 1.3 | **PASS** |

**160/160 局全部完成。** 四图差值仍全为正，方向没有翻转；但可计算比值的两张图里
只有留出图达线，**「四图全达线」不成立**。留出图从未参与训练却最稳（探索性 1.722 →
正式 1.664），说明候选确实学到了可泛化的东西，但还不足以支撑替换四档。

## 7 结论边界与下一步

1. **四档 `experimental` 保留，本轮未改动任何 `data/telemetry/bot_profiles/*.json`**，
   `GameState.profile_for_difficulty()` 与默认 `baseline_v0` 逐字不动。
   已合入四档的 160 局验收 0/4 达线是既成事实，不因出现更优候选而翻案。
2. `g9i9` 只是**一个**候选基因组，不能凭它重造 rookie/veteran/elite/ace 四档；
   四档如何从进化结果派生属于设计规格问题，原文不在本机，**不要凭推理填设计参数**。
3. 候选档案没有经过 `behavior_check` 之外的行为验收，也没有实机观感验证。
4. 正式规模复验已定稿：**1/4 达线（留出图 PASS、商场 FAIL、两图比值无定义）**，
   方向为正但幅度不足以达标。下一步顺序：先补回 P2 规格原文确认「四档派生规则」
   与「负均分图的达标判据」（当前判据在负均分图上根本算不出比值）→
   再决定是继续增加代数 / 改适应度地形，还是重新设计候选 →
   由制作人决定是否替换四档 → 替换后重跑 160 局独立种子验收 →
   四图全达线才摘 `experimental`。**本轮不替制作人做这个决定。**
5. 完整进化产物留在仓外 `_scratch/`，仓库只收报告与结构化账目，工作区保持整洁。


---

<a id="readme"></a>

## README（原 docs\qa\map-audit-20261111\README.md）

# 两张 WIP 图的几何账分类处置（2026-11-11）

> **本文件不是验收报告。** 审计仪器明确返回 `map_acceptance: not_assessed`、
> `engine_error_gate: external_runner_required`，`map_audit` 套件本次只完成 2 项检查
> （仪器自身的完成与错误闸门）。本轮做的是**把候选清单逐类归因并入账**，
> 不把「候选不是阻断缺陷」偷换成「地图验收通过」。

## 1 复现

```powershell
cd F:\Dev\Projects\game-lab\cqb-villa-breach
python tests/run_regression.py --godot <Godot 4.7.2 console> `
  --output F:\Dev\Projects\game-lab\_scratch\regress\mapaudit-20261111 `
  --suites map_audit --audit-maps 4 5 --no-import
```

引擎 `4.7.2.stable.official.ed1daf0bf`，`villa_mode=runtime`，种子 `20261005`，
胶囊 r=0.34 / h=1.80，带宽判据 0.06。结果：`map_audit passed=true / checks=2 /
failed=0 / engine_errors=0 / warnings=4`，耗时 18.59s，`candidate_summary_groups=328`。
全量产物（355KB `map-audit-findings.json` + 380KB 日志）留在 `_scratch/regress/mapaudit-20261111/`，
入仓的是压缩后的 [`findings-summary.json`](findings-summary.json)。

## 2 候选账（本次实测）

| 类别 | 图 4 教学楼 | 图 5 电视台 | 11-03 旧账（教学楼） |
|---|---:|---:|---|
| `doors` 门口净空 | 18 | 3 | — |
| `navfit` 导航格 | 26 | 26 | 26 |
| `islands` 不可达采样组 | 26 | 7 | 26 |
| `anchors` 锚点落面 | 24 | 2 | 19 |
| `edges` 图外边缘 | 60 | 46 | 60 |
| `overlap` AABB 粗判 | 19 | 3 | 19 |
| `swing` 门扇开合 | 68 | 0 | 100 |
| **合计** | **241** | **87** | 250（旧列法） |

电视台七类数字与 2026-11-04 那次 `map_audit --audit-maps 5` **逐项一致**，可复现。
教学楼的 `anchors 19→24`、`swing 100→68`、新增 `doors 18` 与 11-05 之后
P1 前半的卡门修复 / 开门方向改动同一时段，**候选清单随版本变化**，
旧数字不得再当现状引用（AGENTS.md 与 README 的旧清单已同步标注）。

## 3 可达性归因（本轮最有价值的一条）

`query_counts`：教学楼 `partial=767 / reachable=3178`（可达率 **80.56%**），
电视台 `partial=20 / reachable=854`（可达率 **97.71%**）。

对 787 条 `query_failures` 逐条解析起终点 Y 后：

| 指标 | 教学楼 | 电视台 |
|---|---:|---:|
| partial 总数 | 767 | 20 |
| 跨层查询（\|ΔY\|>2m） | 442 | 10 |
| `end_gap>2m` | 598 | 7 |
| **其中由跨层查询产生** | **442（73.9%）** | 3 |
| `end_gap≤1m`（贴边擦碰） | 42 | 0 |
| `end_gap` 中位 / 最大 | 24.82m / 68.0m | 1.38m / 29.55m |

**结论**：教学楼那些看似「大范围不可达」的记录，主要是审计仪器做
**跨楼层全对全路径查询**时，把 4F/B3F 锚点直接当同层目标，`map_get_closest_point`
吸附到别层导致 `end_gap` 被 3D 距离放大。它不是同层导航断裂的证据。
仓库已有 `scripts/classroom/nav_stitcher.gd`（MST 缝合器）负责跨层连接，
`classroom_smoke` 的锚点可达断言（11 项）也独立于这份候选清单。
同层且 `end_gap>2m` 的 156 条才是后续真要逐条看的部分，本轮未逐条销账。

## 4 分类处置

| 类别 | 根因 | 处置 |
|---|---|---|
| `doors` / `anchors` | 门里点水平吸附偏 0.68–0.78m；撞的多是顶高 0.74–0.81m 的护墙板 / 踢脚线等低矮装饰碰撞体 | **入账不修**（沿用电视台先例：门前落点擦碰）。胶囊实际可通过，仪器用标准体积碰撞把矮件当障碍 |
| `navfit` | 每条都是 `挡 N 格（**硬堵 0**）`，墙体占导航格但无阻断 | **入账不修**，无硬堵即无阻断 |
| `overlap` | `墙体 ↔ 墙体` 的 AABB 相交 / 共面粗判（教学楼 5210 对、最深 0.78m；电视台 474 对、最深 1.05m） | **入账不修**：拼接处包围盒重叠是粗判口径，非视觉穿插 |
| `edges` | 图外 / 屋顶边缘 `往外 0.55m 掉下去 40m 内什么都没有` | **入账不修**：`main.gd` 有图外兜底，沿用电视台先例 |
| `swing` | 门开 95° 与矮护墙板 / 门框相交（教学楼 68 条） | **待实机**：headless 只能证碰撞相交，证不了门扇观感；留作体验验收项 |
| `islands` | 采样点落在楼板 / 屋顶面（如教学楼 `(5.71, 12.92, -26.65)`，接近 4F 顶面） | **待分层复核**：需按层分组重查，不能据此判整层不可达 |
| 电视台 `anchors` 2 条 | 仪器自述 `y=1.0 / y=8.0 有导航顶点，当前采样未验证可达（不能据此判整层不可达）` | **入账不修**，采样覆盖限制 |

**没有发现新的阻断性几何缺陷**；`硬堵 0` 与两张图的冒烟绿（各 11 项）互相印证。
但这只说明候选清单里没有必须立刻修的东西，**不等于几何账已验收结清**。

## 5 分数线（par）

| 图 | 当前 par 来源 | 状态 |
|---|---|---|
| 教学楼 | `diag_route` 导航巡回实测 **546.6m** × villa 口径折算 | 数值来自导航实测，**未实机校准**；`classroom.mission.json` 的 note 已注明「教室深处锚点待课桌 nav 修复」 |
| 电视台 | 导航巡回实测 **709.8m** × villa 口径 0.394/0.533/0.695 得清剿行，其余玩法按教学楼相对比例缩放 | **估算值，未实机校准**，挂验收点 A |

本轮**没有**改动任何 par 数值：headless 能复核导航距离，但「一局实际打多久、
难度是否合适」只能由真人实机跑出来，这正是两个 par 缺的那一半。
**实机校准是本步骤唯一无法自动完成的收口项**，不得用导航实测冒充。

## 6 仍未结 / 下一步

1. `map_acceptance` 仍是 `not_assessed`；`map_audit` 是探索性仪器，不进 `--all`。
2. 教学楼同层 `end_gap>2m` 的 156 条未逐条销账；建议把审计查询**按楼层分组**后重跑，
   预计能让 `partial` 大幅下降——这属于仪器口径改进，不改地图几何。
3. `swing` 68 条需实机看门扇；`islands` 26 条需分层复核。
4. 两张图的 par 需制作人实机校准；教学楼教室深处锚点仍等课桌 nav 修复。
5. 两张图在 README / FEATURE-MAP 中的状态仍是 **WIP**，本轮只把
   「几何账一条没结」更新为「已审计、分类入账、无阻断项、仍非验收」。

