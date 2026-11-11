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
