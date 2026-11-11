# Bot 学习 P2 大样本重验（2026-11-11）

> 结论：**四档难度继续维持 `experimental`，不作正式难度依据。**
> 本机把每图每档样本从 6 局提到 20 局后，elite 在三张可评估图上**全部不如** rookie；
> 留出图电视台因一个独立的建图缺陷无法评估。原 11-07 裁决不变。

## 1 「提速」的正确结论：是环境，不是算法

原账（`P2_EVOLUTION_REPORT.md`，本机缺失）记录单局墙钟 228–894 秒，据此把
种群 / 代数 / 验收规模一缩再缩。本轮在本机实测：

| 场景 | 单局墙钟 |
|---|---|
| 单进程独占（别墅 / 种子 101 / baseline_v0 / 15000 帧） | **41.2 秒** |
| 8 并行验收（全部 143 局） | 中位数约 64 秒，最短 32.8 秒，最长 272.9 秒 |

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

## 2 结果（独立种子段 990xxx，与进化种子不重叠）

结构化账目见 [`acceptance-summary.json`](acceptance-summary.json)，
逐局结果在 `_scratch/acceptance-20261111/results/`。达标线：训练图交换比 ≥1.5、
电视台留出图 ≥1.3；`elite` 对 `baseline_v0`（即 rookie，`match_score` 守方视角）。

| 图 | elite 局数 / 完成 | elite 均分 | rookie 局数 / 完成 | rookie 均分 | 交换比 | 差值 | 判定 |
|---|---|---:|---|---:|---:|---:|---|
| 别墅（训练） | 20 / 20 | −52.87 | 20 / 20 | −32.19 | 无定义（rookie ≤0） | −20.68 | **未达线** |
| 北仓（训练） | 20 / 20 | −91.75 | 20 / 20 | −79.26 | 无定义 | −12.49 | **未达线** |
| 商场（训练，验收专用） | 20 / 20 | 45.16 | 20 / 20 | 47.66 | 0.948 | −2.50 | **未达线**（旧账 1.13 也红） |
| 电视台（留出） | 19 / 0 | −500 | 4 / 0 | −500 | 无定义 | 0 | **无效：建图失败** |

三张训练图共 **120 局全部正常完成**（`done=true`、无 timeout），
elite 的均分在每一张都低于 rookie。**样本量扩大 3.3 倍后分离度仍为负方向**，
比 11-07 的 2 代 / 小样本结论更稳。`rookie` 均分 ≤0 时比值无定义，
按 `run_acceptance.py` 口径改报差值，不伪造比值。

> 验收赛在 **143/160 局时主动停止**：剩余 17 局全是电视台 baseline，
> 已由单进程诊断确认是下述同一确定性缺陷的重复（每局约 680 秒），
> 继续跑约 24 分钟只产生同样的 −500，没有信息增益。
> 三张训练图均已满 20 局/档，上表结论不随剩余局变化。
> `run_job` 对已完成的局会跳过，修好缺陷后可用同一 `--out` 断点续跑补齐。

## 3 本轮发现的新阻断项：电视台锦标赛开局建图失败

- 现象：地图 5 的局打印
  `[TVSTATION] fit_fail id=start.player problem=wrong_nav_owner at=(0.6, 0.0, 28.0) hits=[]`
  → `ERROR: Mission build failed: wrong_nav_owner: start.player`
  → `[TOUR-ROUND-FAIL] scene not ready mission=5`，`exit_code=1`、每局约 600 秒后退出。
- **单进程独占复现**（`tv_station_s990100_r0_elite`，`--parallel 1`，
  实测 `done=False`、`wall=682.9s`、`--timeout 900` 内未恢复），
  因此**不是 8 并行争用**；与 BotProfile 档案也无关（elite / baseline_v0 都会撞上，
  只是 jobs 顺序里 elite 先跑）。
- `wrong_nav_owner` 出自 `scripts/world/site/tv_station_mission_builder.gd:33`：
  `map_get_closest_point_owner(map, at) != s.nav_region.get_rid()`。
  调用链 `main.gd:103 → tv_station_mission_builder.gd:160 → site_level.gd:174 wait_nav_ready()`。
- **`tv_station_smoke` 不复现**：冒烟是独立场景 `res://tests/site_tv_launch_smoke.tscn`，
  直接 `await Builder.initialize(self)`，不经 `main.tscn` 的正式开局与多区域装配。
  两者导航地图的 region 归属状态不同，这是最可能的根因方向（**尚属假设，未证实**）。
- 影响：留出图交换比**本次不可得**，不能拿 −500/−500 的伪比值下结论。

**本轮没有修改游戏代码**：在没查清 `main.tscn` 与冒烟场景的 region 数量 / RID 归属之前，
改 `fit_error` 或 `wait_nav_ready` 会动到已验收的建图闸门，风险高于收益。
建议下一步打印 `map_get_regions()` / `nav_region.get_rid()` /
`map_get_closest_point_owner(entry)` 三者做对照，再决定是等同步还是修数据。

## 4 结论与后续

1. 四档 `rookie/veteran/elite/ace` 的 `status: experimental` **保留**；
   `GameState.profile_for_difficulty()` 的映射与注释不动，`baseline_v0` 不动。
2. 「按机制合入」仍不等于验收通过；不得用本次 379 项默认六件套绿或
   120 局训练图的完成率冒充 P2 验收通过。
3. 完整进化（10 代 / 12 种群 / 2 局每代 = 240 局）在本机按单局 41–64 秒估计
   约 25–40 分钟可跑完，本轮**未跑**：在留出图建图缺陷未修前，
   重训出来的档案仍无法完成合规验收，先跑等于白跑。
4. 顺序：修电视台建图缺陷 → 本机跑完整进化 → 用同一独立种子段重跑验收 →
   四图全达线后才考虑摘掉 `experimental`。
