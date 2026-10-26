# 本地未推送提交清单（推送前请制作人确认）

更新：2026-10-26。`origin/main` 基线 `bf1bebd2`（PR #88），本地 `main` 领先
**43 笔**（39 笔既有 + `eac71e80` 门禁夹具修复 + `b87106e3` 并行枪械线 + `115b41b2` 主菜单守卫 + 本次文档同步），
全部普通增量提交、可逐笔 revert。推送建议：确认后普通快进推送 `main`（不做 force、不合成分支）。

> 枪械并行线已在 `b87106e3` 提交十枪统一整改；若该线还有后续提交，推送时以
> `git log --oneline --reverse origin/main..main` 的实际清单为准，本表不重复抄全量哈希。

## 如何核对

```bash
git fetch origin
git rev-parse --short HEAD origin/main
git log --oneline --reverse origin/main..main
git diff --stat origin/main..main
```

## 按责任线摘要（2026-10-24..26）

- **本机口径 / 门禁 / 文档瘦身**：CRLF 归一化、Python 显式 UTF-8、AGENTS 本机口径、
  文档瘦身、默认回归改快速四件套、恢复 `gates.json`。
- **性能**：影子预算（最近 4 盏投影，真实别墅 100ms→14.3ms）、引擎遮挡剔除默认开、
  `--perf`/`--seed`/`--variant` 诊断口、敌人 rig 战斗态错峰。
- **G1 发布**：Windows 构建工具与 4060 实机测量（1080p 全屏 ≈90 FPS，源 `22057621`，
  不等于当前 HEAD 构建）；Windows 测试隔离补 `APPDATA`。
- **内容**：三新图转正（北仓·重置 / 双环旅馆 / 商场·重制）、商场满铺装饰、
  标准/硬核/噩梦三档重排、别墅停电第 4 档、血迹/各向异性过滤画面修复。
- **教程 / 回放**：护送/守点/拆弹三课、第三人称跟随/自由飞行回放、
  tactical replay 寻址修复。
- **武器（并行线）**：M870 泵动转生产、M490 折转双管呈现、IR-40 转轮推进、
  每枪配件与保存、战术手电侧挂、VK9 接管、十枪免解锁统一整改（`b87106e3`）。
- **AI / 战斗**：交火横移换边 3s 冷却、反水捡枪提速、掉落枪可击飞/走近补弹。
- **本轮 A**：`eac71e80` 门禁夹具修复（verify 巡逻位移抖动、art_entry 首版测试等待）；
  `115b41b2` 主菜单布局等待期间被换场景的生产根因修复（art_entry 保留快速切场景压力路径）；
  本文档同步（AGENTS/README/FEATURE-MAP/MASTER-PLAN/QA 记录）。

## 待制作人确认

1. **推送分支与时机**：`main`，以及是否等枪械并行线全部收口后再一起推。
2. **影子预算默认值**：观感可接受就维持开；不可接受则把 `--no-shadow-budget` 的逻辑翻成默认关
   （帧率会回到 ~10 FPS 量级，需知悉）。
3. **主观验收**：停电模式的可见度/压迫感、双环旅馆与商场重制节奏、三档难度公平性；
   枪械手感项归并行线，等那条线自己的清单。

## 当前门禁基线（2026-10-26）

- 快速四件套：import 通过，**compile 127 / ui 31 / foundation 110 / mission_launch 57 = 325 项，0 失败，0 引擎错误**。
- 全量 `--all`：当前 **48 套 / 48 绿 / 0 失败 / 0 引擎错误**（SPECS 49，探索性 `map_audit` 按设计显式跑）；
  证据 `_scratch/regress/handover-a-final/summary.json`。
- `verify` 825/0（当前 main，含并行十枪整改；本轮夹具修复单独验时 832/0）、`art_entry` 21/0、`ui` 31/0；
  门禁红的历史与修法见 `docs/qa/gate-reds-20261026/README.md`。
- 生产别墅 runner（不在 48 套内）**未关闭**：`verify_full_mission` 直跑 89/0（约 115s，runner 的 100s 预算在隔离冷缓存下超时）；
  `play_full_mission` 直跑第 2 轮取证 1 红（`B1Floor_Collision` 挡在 B1 取证路线，固定种子 20261019）。
  该两套不计入本轮绿账，下一片单独归因/定预算。
- 证据目录：`_scratch/regress/handover-20261026-*`、`handover-a-*`；日志与存档均在工程外。
