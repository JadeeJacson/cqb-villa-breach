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
