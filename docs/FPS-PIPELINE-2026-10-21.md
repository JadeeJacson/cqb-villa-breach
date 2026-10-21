# 第一人称完整制作 · 管线账（2026-10-21 起）

分支 `feat/fps-pipeline-20261021`（P1）→ `feat/fps-ak-hands-20261021`（P2，PR #43，目标 `feat/fps-hands-feel-20261020` 即 #38 分支），基线 `main@eb0cceb`。完整计划与现状盘点在 Notion「第一人称完整制作 · 现状盘点与总计划」。

## 制作决策（制作人 2026-10-21 确认）

1. 走 PR，不直接推 main；合并需制作人同意。
2. 正式游戏使用 PR #38 的 V4 手臂/手套/双袖；不再考虑"无手版"。
3. 先用 AK（AR 槽）把整条管线做透，再让 P-17 / M870 复用同一套机制与数据格式。
4. 不合并 #38；P2 另开分支，PR 目标指向 #38 分支。
5. **手感基调：前摇后摇不要太大，爽快连贯，像 COD。** 所有姿态数值按"小幅、快进快出"取值。
6. 阶段性成果随时提交到分支。

## P1：状态机核心，纯逻辑

| 文件 | 作用 |
|---|---|
| `scripts/fps/core/fps_state_machine.gd` | 分层状态机：移动层 / 动作层 / ADS 连续量 / 受击叠加层 |
| `scripts/fps/core/fps_weapon_profile.gd` | 每把枪一份的数据表（节奏、各动作时长与标记点）；目前只有 AK |
| `tests/verify_fps_state.gd/.tscn` | headless 回归，输出 `[FPS-STATE] checks=N failed=M`，`run_regression.py` 里为 `fps_state` |

### 设计要点

- **时间**：内部固定 120Hz 整数 tick，`step(dt, inputs)` 只累加。同一段输入在 240Hz…1Hz 帧率下得到同一串事件、同一批 tick 号。
- **弹药唯一权威在 `Weapon`**：状态机只通过 `mag_query` / `reserve_query` 读；开火发 `shot`，换弹在提交标记（AK 为 `mag_seat`）发 `reload_commit`，由 `Weapon` 在事件里结算。未到提交标记就被切枪/近战取消的换弹不结算；已过提交点再取消，弹药保留。
- **打断矩阵**（`INTERRUPTS`）：reload 只能打断 FIRE/INSPECT；melee 可打断换弹；**throw 一旦开始不可被 melee/switch 打断**；switch 可打断绝大多数（含 DRAW 和 HOLSTER 改目标）；其余为 `busy`。被拒的 reload/melee/throw/interact/switch 进 0.2s 输入缓冲。
- **冲刺**：丢 ADS、锁射击；退出冲刺后 0.15s 才可射；冲刺不取消换弹；蹲下不能冲刺。
- **开火**：自动/半自动由 profile 决定；半自动有 0.12s 按键缓冲；空仓只发一次 `dry_fire` 并自动请求换弹；`shot` 事件带连发序号（停火 0.35s 归零）和显式种子的抖动值，不碰全局 `randf`。
- **死亡**：清空动作并发 `action_cancelled(reason=death)`，之后拒绝一切请求；`revive()` 复位。
- **重入安全**：事件处理函数里可再调 `request()`，不会重复结算或留下脏状态。
- **输出**：`snapshot()` 给出 ads / sprint / crouch / air / land / hit 等 0..1 权重和 `action_p`，姿态管线读它。

## P2（PR #43）：AK 实模 + V4 手臂接入正式游戏

| 文件 | 作用 |
|---|---|
| `scripts/fps/core/fps_pose_pipeline.gd` | 姿态管线：把状态机快照 + 事件变成枪身整体刚体偏移（位置+旋转）。弹簧/阻尼分层：后坐、冲刺、拔收枪、近战、投掷、落地、受击、ADS 呼吸/移动摆动；全部纯数据、帧率无关 |
| `scripts/fps/core/fps_weapon_profile.gd` | AK 档位：COD 基调的小幅后坐/摆动数值；换弹倍速 `AK_RELOAD_SPEED` 与 `reload_def()` |
| `scripts/fps/fps_director.gd` | 导演：接管 AR 槽。状态机是唯一时间源；事件 → 旧 `Weapon`/`WeaponManager`（开火、换弹提交、切枪生效、投掷出手）；视图（V4 手臂+AK）只管手与弹匣；回写 `ads_amount`/`vm.ads_t` |
| `scripts/weapons/weapon_manager.gd` | 接线：`USE_FPS_PIPELINE` 开关（`false` 即与改动前一致）、`director`、`_commit_switch()`（由状态机 swap 事件回调） |
| `tests/verify_fps_pose.*` / `tests/verify_fps_director.*` / `tests/fps_fake_view.gd` | 姿态管线与导演的 headless 回归；假视图用真实 rules/timeline 语义 |

### 谁管什么

- **状态机**：现在做什么、做到哪、哪一刻开枪/换弹提交/近战命中/投掷出手/切枪生效。
- **`Weapon`**：弹药、弹匣、弹道、命中、枪声（沿用，没改）。导演只在状态机发 `shot` 时调 `_try_shoot()`。
- **姿态管线**：枪身整体偏移，乘在视图 `transform` 上，手臂跟着枪走。
- **V4 视图**：手臂/手套/双袖与换弹的手和弹匣；换弹时间轴在视图里，导演只设 `rate`、读 `reload_t`，取消时倒放。

### 接管与回退

- 只在当前武器为"步枪"槽（`model_kind == "rifle"`，默认 AR 槽 `ar15`）时接管；P-17、M870 仍走旧路径，P5 复用。
- 接管时 `vm_cam.fov = 75`（V4 手臂按 75° 标定），释放时回 50。视图装配失败 → 丢弃导演，旧路径照常。
- `weapon_manager.gd` 顶部 `const USE_FPS_PIPELINE := false` 即整条管线不挂。

### 实测（沙箱，Godot 4.7.2 headless，无渲染）

- `[FPS-STATE] checks=218 failed=0`、`[FPS-POSE] checks=48 failed=0`、`[FPS-DIRECTOR] checks=103 failed=0`。
- 导演 4 个变异体（去掉换弹提交结算 / 去掉取消倒放 / 去掉投掷出手 / 去掉未提交取消的复位）均被测试抓出（失败 12/3/3/3 项）。
- 集成检查（沙箱专用桩工程 + 真实 `weapon_manager.gd` + 导演 + 假视图，不入库）13/13：接管、自动开火≈10 发/秒、reload 经输入、提交后弹满、切手枪释放/fov 50、切回重新接管、近战走状态机、投掷扣数、死亡释放/复活重新接管。

### 未验证 / 已知空缺（需制作人本机 F6）

- **视觉与手感**：沙箱无法渲染，姿态数值（后坐、冲刺、拔收枪、近战、落地）是按 COD 基调的估值，未见真机画面；性能（4060）未测。
- **抛壳口位置**：导演现在优先复用视图枪的 `WPN_EjectionPort`；仅旧资产缺锚点时使用集中登记的 `FALLBACK_PORT_POS` 并报警。枪口火光/曳光继续挂到 `WPN_Muzzle`。新枪进入正式第一人称前不得依赖该 fallback。
- **HUD 红点**：接管期间临时隐藏 HUD 的 2D 准星红点（视图自带真实红点瞄具）；P6 重写 HUD 时换正式接口。
- **旧 rig 抖动叠加**：`Weapon.try_fire` 仍会触发旧 `ViewModelRig` 的后坐抖动，视图挂在 `holder` 下可能与姿态管线的后坐叠加；若实机偏大，P4 处理。
- **近战伤害**仍由 `Player` 即时结算，状态机的 hit 标记与伤害时刻 P3 对齐。
- **空仓换弹**暂用战术换弹同一套动画（P5 加拉机柄）；视图里的弹匣袋是 lab 占位盒。
- 没有跑全量 `run_regression.py`（沙箱没有完整仓库与 Xvfb）；`main` 上已知红灯不是本系列引入，也未验证。`compile_probe.gd`（CRLF）未改，因此 `compile` 套件不覆盖新脚本，新脚本由各自套件加载。
- 新文件使用 LF 换行与 4 空格缩进。

## 下一步（见 Notion 总计划）

P3 状态动作与衔接（近战伤害对齐 hit 标记、互动/检视、投掷手部动画）→ P4 开火表现（固定后坐弹道、枪机/拉机柄、枪口火焰/烟、按材质弹着点、命中标记、相机层抖动）→ P5 空仓换弹拉机柄、手枪/霰弹复用管线、检视 → P6 受击 UI 与画面（边缘红血丝、方向受击弧、低血量去色/暗角/心跳、可减弱设置）→ P7 S6 性价比项 → P8 收口与设置项。
