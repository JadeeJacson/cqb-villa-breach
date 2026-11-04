# 《零号频道》M0 骨架 · 结账（2026-11-05）

设计：`docs/CHANNEL-ZERO-DESIGN.md`。本阶段在独立 worktree / 分支 `feat/channel-zero-m0` 施工，
基点 main `24e01bae`，不扰动主工作区在途的包三改动。

## 交付

| 件 | 落点 |
|---|---|
| 全作数据表 | `data/horror/channel_zero.json`：6 章（prologue/ch1 = m0，其余 outline）、3 电力节点、10 门禁、10 屏幕、资源账（手枪弹 45 = 分章 12+15+12+6、霰弹 8 = 4+4、磁带 7 盘主线 3）、13 条序章+第一章事件 |
| 剧本导演 | `scripts/horror/horror_director.gd`：trigger→actions 数据驱动、requires 门控、power 一层链式触发（带重入保护）、检查点强制补发 critical、非内建动作走 action_sink |
| 电力/门禁进程 | `scripts/horror/horror_progression.gd`：achieve 集合、门禁双条件（如上 2F 需复电+磁带）、act4 模式同表反向重锁 |
| 广播屏幕 | `scripts/horror/horror_screens.gd`：屏幕状态真值、herald 预告队列（7 秒延迟、到期按 due+提交序交付）、纯逻辑无场景依赖 |
| 可运行入口 | `scenes/horror/channel_zero.tscn` + `scripts/horror/horror_mode.gd`：电视台实景建图（不刷主线敌人/人质/物证）、玩家街道出生、进房判定→导演、interact/pickup 挂点、灯光三态（normal 1.0 / blackout 0.05 / broadcast 0.4，逐灯记初始能量） |
| 测试 | `tests/horror/channel_zero_smoke.*`（21 项：数据账/导演/进程/场景四组），已注册 `tests/run_regression.py` SPECS 为 `horror_smoke`（全量集；未进默认六件套，M2 切片验收后再议） |
| 捕获工具 | `tests/horror/channel_zero_capture.gd`：同机位三态灯光进度凭证（需图形渲染，工程外目录输出） |

## 验证（沙箱 Godot 4.7.2，2026-11-05）

`run_regression.py --suites compile ui foundation mission_launch classroom_smoke tv_station_smoke horror_smoke`：

- import 通过；compile 145/0、ui 37/0、foundation 116/0、mission_launch 57/0、classroom_smoke 11/0、tv_station_smoke 11/0、**horror_smoke 21/0**，全程引擎错误 0。
- 沙箱注记：新 worktree 缺 gitignored 的贴图文件（`assets/**/*.jpg` 等只在用户本机/主工作区存在），首跑 compile 出现 27 条缺资源引擎错误；从主工作区 rsync 补齐 ignored 资产后归零。此为环境差异、非代码问题，用户本机完整工作区不存在。

## 捕获审图留账（2026-11-05 三态同机位捕获，沙箱 OpenGL 软渲染）

- 三态灯光在玩家视角下可辨：normal → blackout 整体压暗转蓝 → broadcast 走廊恢复部分照明。
- **留账 1**：blackout 态天花板灯板仍呈亮白——灯板是自发光材质摆件，M0 灯光状态只缩放 OmniLight 能量，未关自发光。M2 灯光三态做精时须把灯板 emissive 一并纳入状态表，否则「断电」不成立。
- **留账 2**：玩家出生即持主线默认步枪，与本作「序章无枪、保安室取 P17」不符。M1 接主播时一并加 horror 出生配装覆盖（无枪开局），在此之前入口场景仅作系统验证用。

## 未做（按规划分期，不是欠账）

- 主播实体与遭遇闭环 → M1；英雄屏真渲染（第二相机）→ M2 评估，先以意图预告数据成立。
- 真交互/拾取接线（准星交互、拿枪）→ M1/M2 随主播与切片推进；M0 的 interact/pickup 是导演挂点，已由测试走通。
- 主菜单入口 → M2；存档/检查点持久化 → M3 全程贯通时接（不改主线存档格式，本模式独立）。
- 灯光亮度终值与恐怖节奏 → 实机验收点 D（与 A/B 并列），沙箱软渲染不冒充。

## 回退

本阶段全部为新增文件 + `tests/run_regression.py` 一行注册 + `docs/FEATURE-MAP.md` 一行；
删除 `data/horror/`、`scripts/horror/`、`scenes/horror/`、`tests/horror/` 并还原两处登记即完全回退，主线零影响。
