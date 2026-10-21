# 第一人称完整制作 · 管线账（2026-10-21 起）

分支 `feat/fps-pipeline-20261021`，基线 `main@eb0cceb`。完整计划与现状盘点在 Notion「第一人称完整制作 · 现状盘点与总计划」。

## 制作决策（制作人 2026-10-21 确认）

1. 走 PR，不直接推 main；合并需制作人同意。
2. 正式游戏使用 PR #38 的 V4 手臂/手套/双袖；不再考虑"无手版"。
3. 先用 AK（AR 槽）把整条管线做透，再让 P-17 / M870 复用同一套机制与数据格式。
4. 不合并 #38；需要的资产与握形数据只读搬运。

## P1（本 PR）：状态机核心，纯逻辑

| 文件 | 作用 |
|---|---|
| `scripts/fps/core/fps_state_machine.gd` | 分层状态机：移动层 / 动作层 / ADS 连续量 / 受击叠加层 |
| `scripts/fps/core/fps_weapon_profile.gd` | 每把枪一份的数据表（节奏、各动作时长与标记点）；目前只有 AK |
| `tests/verify_fps_state.gd/.tscn` | headless 回归，输出 `[FPS-STATE] checks=N failed=M`，已在 `run_regression.py` 注册为 `fps_state` |

**本 PR 不改任何现有运行时脚本**（`player.gd` / `weapon.gd` / `weapon_manager.gd` / `viewmodel_rig.gd` 均未动），所以对现有玩法零影响，只新增文件。

### 设计要点

- **时间**：内部固定 120Hz 整数 tick，`step(dt, inputs)` 只累加。同一段输入在 240Hz…1Hz 帧率下得到同一串事件、同一批 tick 号。
- **弹药唯一权威在 `Weapon`**：状态机只通过 `mag_query` / `reserve_query` 读；开火发 `shot`，换弹在提交标记（AK 为 `mag_seat`）发 `reload_commit`，由 `Weapon` 在事件里结算。取代"换弹计时器结束才结算"。未到提交标记就被切枪/近战取消的换弹不结算；已过提交点再取消，弹药保留。
- **打断矩阵**（`INTERRUPTS`）：reload 只能打断 FIRE/INSPECT；melee、throw 可打断换弹；switch 可打断绝大多数（含 DRAW 和 HOLSTER 改目标）；其余为 `busy`。被拒的 reload/melee/throw/interact/switch 进 0.2s 输入缓冲。
- **冲刺**：丢 ADS、锁射击；退出冲刺后 0.15s 才可射；冲刺不取消换弹；蹲下不能冲刺。
- **开火**：自动/半自动由 profile 决定；半自动有 0.12s 按键缓冲；空仓只发一次 `dry_fire` 并自动请求换弹；`shot` 事件带连发序号（停火 0.35s 归零）和显式种子的抖动值，不碰全局 `randf`。
- **死亡**：清空动作并发 `action_cancelled(reason=death)`，之后拒绝一切请求；`revive()` 复位。
- **重入安全**：事件处理函数里可再调 `request()`（如标记点里取消换弹），不会重复结算或留下脏状态。
- **输出**：`snapshot()` 给出 ads / sprint / crouch / air / land / hit 等 0..1 权重和 `action_p`，P2 起的姿态流水线读它。

### 实测（沙箱，Godot 4.7.2.stable.official.ed1daf0bf，headless）

- `res://tests/verify_fps_state.tscn`：`[FPS-STATE] checks=217 failed=0`，退出码 0，日志无 `SCRIPT ERROR` / `ERROR:` / ObjectDB 泄漏警告。
- 三个变异体（冲刺不再锁射击 / 换弹改成结束时结算 / 近战不能打断换弹）各自让测试变红，说明断言有效。
- 随机输入压力 2×20000 步（4 种帧率混合）：不变量成立，两次重放事件序列逐条相同。

### 未验证 / 已知空缺

- 没有在完整工程里跑全量 `run_regression.py`（沙箱没有仓库完整副本，也无 Xvfb）；只跑了 `fps_state` 一个套件。`main` 上已知红灯（legacy `verify` 3 项伤害射线、ObjectDB 退出警告）不是本 PR 引入，也未验证。
- 新文件使用 LF 换行与 4 空格缩进；仓库里 `compile_probe.gd` 是 CRLF，其他文件有 LF。本 PR 没有改 `compile_probe.gd`，因此 `compile` 套件不会覆盖新脚本（`fps_state` 套件本身会加载它们）。
- 空仓换弹 / 近战 / 投掷 / 互动 / 检视的时长是占位值，P3/P5 在手臂实模上校准。
- `docs/REFACTOR-2026-10.md`（70KB）没有在本 PR 追加：当前只有整文件写入的接口，不适合改大文件。需要时请指示，或在能用 git 的环境里补一条。
- 手感类（体感、帧率、4060 性能）需制作人本机 F6 试玩，沙箱无法评价。

## 下一步（见 Notion 总计划）

P2 AK 实模 + V4 手臂接入正式 Player（状态机输出驱动）→ P3 状态动作与衔接 → P4 开火表现 → P5 战术/空仓换弹、手枪、霰弹 → P6 受击 UI 与画面 → P7 S6 性价比项 → P8 收口与设置项。
