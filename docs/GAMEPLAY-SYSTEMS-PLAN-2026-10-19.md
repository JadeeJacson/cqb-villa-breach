# 交互 / 物理道具 / 布娃娃 / 自适应导演 / 回放 / 体验增强 · 实现规划（2026-10-19）

> 状态：**规划**，本次提交只新增本文件，不改代码、不改任何测试，没有任何测试通过声明。
> 来源：制作人与 Notion AI 的讨论（2026-10-19），已按仓库现状核对后修正。Notion 原页：<https://app.notion.com/p/364efd21a16b4b61a6522a7f33504355>
> 核对基准：`main` @ `d4a0f99`。实际读过的文件：`project.godot`、`docs/ENGINEERING-STANDARDS.md`、`docs/TAKEOVER-2026-10-19.md`、`docs/door-interaction-plan.md`、`scripts/core/event_bus.gd`、`scripts/core/sound_bus.gd`、`scripts/core/audio_manager.gd`、`scripts/world/objective_director.gd`、`scripts/world/evidence.gd`、`scripts/props/prop_glass.gd`、`scripts/props/prop_glass_fx.gd`；其余只看了目录。
> **没读过**、开工前必须先读：`door.gd`、`player.gd`（交互段）、`enemy.gd`、`hears.gd`、`effects.gd`、`weapon.gd`、`game_manager.gd`、`hud.gd`、`deterrence.gd`、`prop_clutter.gd`、`prop_furniture.gd`、`furniture_kit.gd`。文中凡涉及这些文件的字段名和行为都标了「待核」。
> 编号 S1–S6 只在本文件内使用，与 `door-interaction-plan.md` 里的短板编号 S1–S9 无关。
> 与当前制作线的关系：`TAKEOVER-2026-10-19.md` 的默认接续点仍是 PR25 第二轮。本规划**不抢占**它，按 M5/M6 排期；不要在 PR23/PR25 的 Draft 分支上顺带实现。

---

## 0. 讨论结论摘要

| 问题 | 结论 |
| --- | --- |
| 场景交互（柜子拿东西、开门） | 门已有成熟实现，按 `door-interaction-plan.md` 继续；柜门、抽屉、开关、电器抽一个通用交互接口，玩家与搭档共用（S1） |
| 物件物理（撞开椅子、玻璃、打飞摆件） | 可推/可打飞的小件用刚体 + 手动冲量；玻璃已有 `prop_glass_fx.gd`，只做接线和增量（S2） |
| 人物布娃娃 | 用 `PhysicalBoneSimulator3D`，只给约 15 根主骨做物理；必须等 Skeleton3D 角色（V2/V3）替换生产 Enemy，`humanoid_rig.gd` 程序化关节不能直接上（S3） |
| 敌人强化学习、学习玩家 | **不做在线机器学习**。主体保留状态机（E1–E6）；「学习玩家」用统计 + 规则的自适应导演（S4）；强化学习只作为后续离线实验，且 Godot RL Agents 的 ONNX 推理需要 Godot .NET 版，本项目是 GDScript |
| 死亡回放 / 全局自由视角回放 | 录**状态快照**，不录输入：物理与 GDScript 浮点不保证可重放。先做死亡回放，再做整局回放与拖动（S5）。录制框架宜早于其他新系统定下 |
| 低成本高收益体验项 | 14 项，**其中不少仓库里已有**，S6 逐项标了现状，只做增量 |

建议顺序：S5 录制框架（S5.1–S5.3）→ S1 → S2 → S6 第一梯队 → S3（等角色替换）→ S4 → S5 回放端 → S6 其余。

---

## 1. 与现有代码的对照（先读这一节）

| 主题 | 仓库现状（已读到的） | 本规划的处理 |
| --- | --- | --- |
| 门 | `door.gd`（约 35 KB）：`StaticBody3D` + 手写 `_physics_process` 推角度；玩家 5 种入口、AI 4 种入口、锁门逐脚累加 `KICK_ODDS`、`CRACK_ANGLE=28°` / `PEEK_ANGLE=18°`、`gap_slot()`、`ai_clear_way()`、`doorway_occupied()`。`door-interaction-plan.md` 第 6 节列了不做项：tween、RigidBody 门、`HingeJoint3D`、改门尺寸与 `KICK_ODDS` | **两条路线并存**：短期按 `door-interaction-plan.md` 增量改进；同时保留 S1.4 的**门系统替换候选方案**（制作人 2026-10-19：现有门效果一般，考虑更换）。是否替换由制作人决定 |
| 交互入口 | `player.gd` 有 `current_interact_text` 门分支（行号见 door 规划，待核）；`Evidence.take()` 是另一条交互 | 抽象接口时保留现有入口与文案契约 |
| 碰撞位 | `project.godot` 没有给层命名；代码里直接用位值：`1` 世界、`4` 门板（`DOOR_LAYER`，碎片/弹壳 `mask = 1 \| 4`）、`2 \| 8` 被 `doorway_occupied()` 当作「人」、`16` 物证；弹壳和玻璃碎片 `collision_layer = 0` | 保留「命名碰撞层表」作为**候选重整方案**（见下文「碰撞层重整候选」），制作人考虑更换；采用前先盘点所有位值并做迁移表，迁移单独成切片 |
| 玻璃 | `prop_glass.gd` + `prop_glass_fx.gd`：`shatter(at, dir, gain)`、14 片 `RigidBody3D` 碎片、全局上限 64、寿命 7 s、`SoundBus.ping(GLASS)`、4.6 m 内爆炸破窗、裂纹变体、框上残留锯齿。文件头写着 weapon.gd 接线「待制作人点头」 | 不重做；S2 只做接线核对与增量 |
| 声音 | `SoundBus`：16 种声音 kind、半径与警觉增益表、`step_gain(surf)` 地面材质倍率。`AudioManager`：全部程序合成；枪声有近/远（低通）两版，16 m 切换；已有 `hit_marker`、`kill_confirm`、`heartbeat`、`flash_ring`、`whiz`、`voice_contact/flank/reload/man_down/confirmed`、`buddy_engage/hurt/down/ack/hold`、`surrender`、`slowmo`、`step_*`、`casing_drop` | S6 中的声音项多数是增量；没看到混响总线 |
| 事件 | `EventBus`：`player_damaged`、`enemy_died`、`enemy_surrendered`、`alert_share`、`evidence_taken`、`hit_confirmed(killed)`、`stats_shot_fired/hit`、`run_started`、`run_finished(result)`、`objective_beat` 等 | S4/S5 直接订阅；新信号按 door 规划的规矩追加，不重排 |
| 「导演」命名 | `objective_director.gd` 已是**目标导演**（读秒、数人、判收工、剧情 beat） | S4 改叫**自适应导演**（拟 `adaptive_director.gd`），不与目标导演混用 |
| 物证 | `evidence.gd`：`StaticBody3D`，层 16，`take()` 后发 `evidence_taken` | S1 拾取复用这一模式 |
| 物理引擎 | `project.godot` 未显式设置 `physics/3d/physics_engine` | 先在编辑器确认实际引擎；若切 Jolt，单独一个切片 |
| 慢动作 | `objective_director.gd` 注释提到 GameManager 有「慢动作那一套」 | S5 死亡回放的慢放先复用它（待核） |
| 人物 | 生产 Enemy 用 `humanoid_rig.gd` 程序化关节；PR24 人物 V3 骨架 Stage 1 仍是候选（右腕门槛失败） | S3 等 Skeleton3D 角色真正替换生产 Enemy |

---

## S1 交互框架 + 门（修正版）

### S1.1 通用交互接口（门之外的新东西）

拟建 `scripts/interact/interactable.gd`（`class_name Interactable`），给**柜门、抽屉、灯开关、电视/收音机、可拾取物**用：

- `get_prompt(actor) -> String`、`can_interact(actor) -> bool`、`interact(actor, mode)`；`mode` 区分点按 / 按住。
- 玩家侧复用 `player.gd` 现有的交互射线与 `current_interact_text`（待核具体实现）：射线命中 `Interactable` 时取它的提示文案；命中门时走原门分支，**不改门分支语义**。
- 搭档复用同一接口：命令执行时调 `interact(buddy, mode)`。
- 交互完成后经 `EventBus` 发事件（S4/S5 要用），新信号追加在对应分组末尾。

### S1.2 门：按 `door-interaction-plan.md` 执行

- 3.1 事件总线 4 条信号（`door_kicked` / `door_breached` / `door_state_changed` / `door_shot_pierced`）→ 3.2 `ai_open` 人挡 → 3.3 远距离可读 → 3.4 HUD「剩 N 脚 / 缝宽」→ 3.5 双开门 `partner`。
- 若不替换门系统，本规划对现有门**只追加两条需求**，都基于 3.1 的信号：
  1. **E1 听觉遮挡接门开度**：`hears.gd` 订阅 `door_state_changed` 或直接查询门开度（`door.gd` 开度字段名待核），让关着的门真正衰减声音。
  2. **S5 回放录制**：门开度变化写入回放事件流。
- 不替换时：不新增门洞导航区，锁门与 AI 过门继续由 `ai_clear_way()` 处理。门口偶发 `timeout_map_sync` 的压力测试另列。

### S1.3 柜门、抽屉、拾取

- 柜门：门的缩小版逻辑，`StaticBody3D` + 手写推进角度，**沿用 door.gd 的纪律，不用 tween**；没有导航和 AI 入口。
- 抽屉：同样手写推进，沿本地 Z 平移 `0..depth`。
- 物品只是数据：拟建 `ItemDefinition`（Resource：id、名称、类别如证据/弹匣/钥匙）+ 柜内 `LootSlot`。拾取复用 `Evidence` 的模式：关碰撞、移除视觉、发事件。证据类继续发 `evidence_taken`，不另造。
- 钥匙开锁：门端只读「是否持有 `key_id`」，不改 `KICK_ODDS`。

### S1.4 门系统替换候选方案（制作人考虑更换，待决定）

> 制作人 2026-10-19：现有门在游戏中效果一般，会考虑更换。本节是替换的候选设计，**不是已批准的实施项**。`door-interaction-plan.md` 的「不做」列表与本节冲突处，以制作人最终决定为准；决定后在 `producer-decisions` 类文档登记。

**先吸取现有门文档记录的三次教训**（替换方案必须正面回答）：

| 历史教训（door-interaction-plan.md 第 6 节） | 替换方案的对策 |
| --- | --- |
| tween 让 seek 速度不可控，AI 的 `is_busy` 检查失效 | **不用 tween**：继续在 `_physics_process` 里按角速度手写推进角度，`is_busy` 语义保留 |
| v2.x RigidBody 门被 AI 撞得满屋飞，「门挡路径」必红 | 门扇用 `AnimatableBody3D`（运动学刚体，`sync_to_physics = true`），不受力、不会被撞飞，但转动时能推开 S2 的 B/C 级道具 |
| v3.6 前 `HingeJoint3D` 让 AI 被自己的力互锁 | 不用关节，角度由脚本决定 |

**结构**：`Door`（Node3D，原点在门轴）→ `Leaf`（`AnimatableBody3D`，门板层）→ 网格 + 碰撞盒；两侧各一个 `InteractArea` 判断玩家在哪一侧。数据拆到 `DoorDefinition`（Resource：宽、最大角、可否上锁、可否踹开、材质噪声系数、`key_id`）。

**状态**：`openness`（-1..1，正负表示往哪侧开）、`locked`、`broken`、`blocked_by`（被楔子/家具挡住）。

**操作**（在现有 5 种入口基础上）：

| 操作 | 输入 | 行为 | SoundBus |
| --- | --- | --- | --- |
| 开 / 关 | E 点按 | 手写推进到 0 或 1，约 0.6 s | `DOOR_PUSH` |
| 开缝 / 慢开 | 按住 E + 滚轮 | 每格 ±0.08 开度，≤ 0.25 视为「缝」 | `DOOR_SLOW` |
| 踹门 | 现有踹门键 | 0.15 s 冲到 1；锁着时沿用 `KICK_ODDS` | `DOOR_KICK` |
| 撬锁 | 长按 E 3 s | 进度条，可被打断 | `DOOR_SLOW` |
| 窥视镜 | 门缝 + 装备镜子 | 切到门下视角 | 无 |

- **被挡住**：受阻超过 0.2 s 且角速度接近 0 就停在当前开度，记 `blocked_by`；这也是 S4「门后放楔子」的基础。
- **导航**：每个门洞单独一个小 `NavigationRegion3D`，锁上/被楔住时 `enabled = false`；切换后等待 `NavigationServer3D.map_changed` 再发寻路。门口已有 `timeout_map_sync` 风险，必须加压力测试：40 次快速开关门 + 3 个 AI 同时过门，日志里该错误计数为 0。
- **Blender 约定**：门扇原点放在门轴；对象名 `door_<房间>_<序号>`；glTF 自定义属性 `interact=door`、`door_def=…`、`door_id=…`；导入后处理脚本（`EditorScenePostImport`）按属性自动生成 `Door` 节点。`door_id` 以 `villa_blueprint.json` 门洞为准。
- **必须保持的旧契约**（迁移清单，替换前逐项写测试）：`ai_clear_way()` 返回值集合、`doorway_occupied()`、`gap_slot()` 返回字段 `at` / `dir` / `slot_m`、门下缝 0.12 m（`_check_lean_pose` 在用）、子弹穿透 `pen_mat = wood_door`、弹壳与道具被门板接住、`unlock_how` 记录、door 规划 3.1 的 4 条信号。
- **迁移方式**：新门作为独立实现（拟 `scripts/world/door_v2.gd`）先在实验室场景并行存在，按地图逐张切换，旧 `door.gd` 保留可回退；不在一个切片里同时换门和改 AI。

**验收**：迁移清单上的旧断言全部继续通过；开缝 ≤ 0.25 时玩家胶囊过不去；锁门时门洞导航区关闭、AI 不规划过门路径；门推椅子被挡住时停在当前开度、不穿模；踹门破锁按种子可复现；`timeout_map_sync` 压力测试计数为 0。

### S1 验收

- 隔墙射线拿不到交互；超出交互距离不提示；搭档与玩家调同一接口结果一致。
- 门：按 `door-interaction-plan.md` 第 7 节验收；另加 E1：同层隔一扇关门的抑制枪声听不见，门全开后同一枪声能听见；踹门 25 m 警觉的原断言不变。
- `enemy.gd` 的门相关区段 `git diff` 只含 E1 接线。


## 碰撞层重整候选（制作人考虑更换，待决定）

> 现状是代码里直接写位值、`project.godot` 没有层名。下表是候选的命名方案，**采用前**先全仓盘点所有 `collision_layer` / `collision_mask` / `*_LAYER` 常量，做「旧位 → 新层」迁移表，迁移单独成一个切片，只改位值不改行为，并跑涉及碰撞的全部套件。

| 层 | 名称 | 谁在这层 | 与谁碰撞 |
| --- | --- | --- | --- |
| 1 | world_static | 墙、地板、楼梯（Blender `-colonly`） | 全部 |
| 2 | player | 玩家胶囊 | 1、3、4、6 |
| 3 | npc | 敌人、搭档胶囊 | 1、2、3、4、6 |
| 4 | doors | 门扇、柜门、抽屉 | 1、2、3、5 |
| 5 | props_dynamic | 椅子、摆件 | 1、4、5、6 |
| 6 | debris | 玻璃碎片、碎屑 | 只与 1 |
| 7 | interact | 交互探测（无实体） | 只被交互射线检测 |
| 8 | hitbox | 命中区 / 物理骨 | 只被武器射线检测 |
| 9 | ragdoll | 布娃娃物理骨 | 1、4、5 |
| 10 | evidence | 物证（现位值 16） | 只被交互射线检测 |

要点：碎片之间不互撞；布娃娃不撞玩家胶囊；武器射线检测 1 / 4 / 5 / 8 和玻璃。现有「弹壳与碎片 `collision_layer = 0`、永远不成为路障」的纪律保留（表中 debris 层只用于需要被检测的碎屑）。

**注意位值与层号的区别**：层号 n 对应位值 `1 << (n-1)`。现有代码的 `4` 是第 3 层、`8` 是第 4 层、`16` 是第 5 层，迁移表必须按位值逐个对照，不能按数字直接替换。

---

## S2 物理道具

### S2.1 引擎

- 先确认当前实际物理引擎。若决定切 Jolt：单独一个切片，只改这一项，跑 `door_space`、`nav_ready`、`spawn`、`verify`，失败数为 0 且检查数不降。

### S2.2 道具分级

| 级别 | 例子 | 节点 | 碰撞 | 导航 |
| --- | --- | --- | --- | --- |
| A 固定 | 床、沙发、书柜、大桌 | `StaticBody3D`（现状，待核 `furniture_kit.gd`） | 盒子组合 | 烘焙进导航 |
| B 可推 | 椅子、凳子、垃圾桶 | `RigidBody3D`，8–15 kg | 2–4 个盒子或凸包 | `NavigationObstacle3D` 仅避让 |
| C 可打飞 | 花瓶、相框、瓶子、书 | `RigidBody3D`，0.2–2 kg | 单个凸包/盒 | 不影响 |
| D 可破碎 | 窗玻璃、展示柜、杯子 | 现有 `prop_glass_fx.gd` | 完整时一块 `StaticBody3D` | 碎前视作 A |

- 新道具层用空闲位，`mask = 1 | 4`（世界 + 门板，与碎片/弹壳同约定）。B 级是否挡人要单独决定：挡人就要进 `doorway_occupied()` 的考量，先不挡。
- 先从 `prop_clutter.gd` 里挑 C 级候选（待核它现在是静态还是装饰网格）。

### S2.3 推开与打飞

玩家推椅子（`CharacterBody3D` 不会自动推刚体）：

```gdscript
for i in get_slide_collision_count():
    var c := get_slide_collision(i)
    var rb := c.get_collider() as RigidBody3D
    if rb:
        var push := -c.get_normal()
        push.y = 0.0
        rb.apply_central_impulse(push.normalized() * PUSH_FORCE * get_physics_process_delta_time())
```

子弹打飞（`apply_impulse` 第二个参数是相对刚体原点的偏移，不是世界坐标）：

```gdscript
var rb := hit.collider as RigidBody3D
if rb:
    rb.apply_impulse(ray_dir * impact_impulse, hit.position - rb.global_position)
```

`impact_impulse` 初值：手枪约 2、步枪约 4、霰弹每颗约 1.2（N·s，待实测）。`weapon.gd` 是并行热点，接线只加最小一段。

### S2.4 玻璃（增量，不重做）

1. 核对 `weapon.gd` 是否已在命中带 `glass_fx` meta 的碰撞体时调用 `shatter()`；没接就按 `prop_glass_fx.gd` 头注释的「两行」接上（需制作人点头）。
2. 穿透：命中玻璃后排除该碰撞体继续打下一段，伤害打 0.9 折（与现有 `pen_mat` 穿透表的关系待核）。
3. 地面玻璃渣：碎后在窗下留一块贴片，地面材质标 `glass`，复用已有 `step_glass` 与 `step_gain`。
4. 不改 `SHARD_MAX=64`、`SHARD_LIFE=7.0`、`GLASS_KIND` 与碎片 `collision_layer=0` 的约定。

### S2.5 性能预算（RTX 4060 笔记本，待实测）

| 项 | 上限初值 | 超出时 |
| --- | --- | --- |
| 同时活动的 B + C 刚体 | 48 | 最早静止的强制休眠 |
| 玻璃碎片 | 64（现有） | 现有逻辑回收最旧 |
| 布娃娃（S3） | 6 | 最早的冻结 |

所有刚体 `can_sleep = true`；离玩家 25 m 外且不可见的 `freeze`。

### S2 验收

- 冲刺撞椅子会移动，蹲走不会把椅子撞飞；超出上限时活动刚体数不超标。
- 玻璃：子弹命中会碎；碎后子弹继续命中后方目标；碎玻璃声被 E1 正确遮挡；现有玻璃相关断言不变。

---

## S3 布娃娃 + 命中区

> 前置：Skeleton3D 角色（V2 或 PR24 的 V3，以届时制作人选定为准）替换生产 Enemy。在此之前只在角色实验室场景里做。

- `Skeleton3D` 下加 `PhysicalBoneSimulator3D`，只给 15 根主骨生成 `PhysicalBone3D`：

| 部位 | 骨 | 形状 | 关节 | 限位初值 |
| --- | --- | --- | --- | --- |
| 躯干 | pelvis、spine 两节 | 盒/胶囊 | ConeTwist | 摆 20°、扭 15° |
| 头 | head | 球 | ConeTwist | 摆 40°、扭 45° |
| 上臂 ×2 | upperarm | 胶囊 | ConeTwist | 摆 80°、扭 45° |
| 前臂 ×2 | lowerarm | 胶囊 | Hinge | 0–140° |
| 手 ×2 | hand | 盒 | ConeTwist | 摆 30° |
| 大腿 ×2 | thigh | 胶囊 | ConeTwist | 摆 60°、扭 20° |
| 小腿 ×2 | calf | 胶囊 | Hinge | 0–140° |

  骨名以实际骨架为准，先导出名单进测试；体重 80 kg，躯干约 50%。手指、扭转辅助骨不做物理。
- **命中区**：每根物理骨的形状同时作为 hitbox，带 `part` 名，传给现有 `take_damage(amount, is_head, from_pos, attacker, part, impact)`（签名来自接手指南，待核）。
- **死亡切换**：关 AnimationTree、关移动胶囊、`physical_bones_start_simulation()`，对命中部位那根骨施加最后一发的冲量，并把切换前的移动速度给骨盆。
- **静止检测**：所有物理骨线速度 < 0.05 m/s 持续 0.5 s，或超过 4 s 强制判定；静止后再调 `_finish_blood_pool`（血泊落在最终位置），然后冻结并计入上限。
- **局部受击**（第二步）：只对被打中的手臂/躯干短时模拟，`influence` 0.6 → 0 用 0.25 s；腿部暂不做。

验收：骨名单一致；4 s 内静止；血泊中心与骨盆最终位置水平距离 < 0.4 m；第 7 个布娃娃出现时最早的已冻结；同一射击序列下 `is_head` 命中次数与改造前一致。

---

## S4 玩家行为统计 + 自适应导演

> 与 `objective_director.gd`（目标导演）分开：目标导演管「这一局要干什么」，自适应导演只在开局前给布点/防守**权重**。

### 原则

- 不做在线机器学习；统计 + 规则，可测、可复现、可解释。
- **决定性**：开局只运行一次，用自己的 `RandomNumberGenerator`，种子 = 关卡种子 ⊕ 档案摘要；不调用全局 `randf()`。**档案为空时布点与现在逐项相同。**
- **公平**：每个针对性调整都要有可察觉的提示（声音、影子、门缝光、搭档提醒）；不在玩家清过的身后刷人；不改伤害与血量（与 E6 一致）。
- **有上限**：任一调整最多偏移 30%；困难 30%、普通 20%、简单 10% 或关闭；首局与教程关闭。

### 统计（拟 `scripts/director/player_profile.gd`，Resource，经 `GameState` 存档，按地图 ID 分开）

| 指标 | 来源 | 用途 |
| --- | --- | --- |
| 各入口使用次数 | S1.2 门信号 / 首次跨过外门 | 加固常用入口 |
| 进门方式比例（开/慢开/踹/窥视/破窗） | 门信号、玻璃 `shatter` | 应对方式 |
| 投掷物使用率 | `EventBus.explosion` | 敌人站位深度 |
| 清房偏向（进门后 1 s 视线偏左/右） | 玩家朝向采样 | 防守点选择 |
| 推进速度 | 房间进入到清空的时间（`rooms.gd`） | 巡逻/据守比例 |
| 死亡位置与原因 | `player_died`、`player_damaged` | 复盘；连续死亡减压 |

指数衰减合并（新局 0.35、旧值 0.65）；每局结束写一次档；旧存档缺字段用默认值。若 S5 已就绪，统计改为离线读回放事件，不在玩法代码里另外埋点。

### 调整

| 调整 | 触发示例 | 改法 | 提示 |
| --- | --- | --- | --- |
| 加固常用入口 | 某入口使用率 > 50% | 附近房间据守者权重 +30%；E4 防守点优先朝向该门 | 门后低声交谈/脚步 |
| 应对闪光 | 投掷物使用率 > 60% | 据守者优先房间深处、背对门的掩体点 | 搭档提醒 |
| 应对踹门 | 踹门比例 > 50% | 常用入口门后放楔子/家具（需 S1、S2） | 门推不动的手感与声音 |
| 清房偏向 | 偏左 > 70% | 两侧角落防守点权重互调 | 无 |
| 节奏 | 推进很快/很慢 | 据守/巡逻比例互调 | 无 |
| 减压 | 同一位置连续死亡 ≥ 2 | 该处调整撤销一局 | 无 |

输出是权重表，交给 `scenarios.gd` 现有布点使用，不直接生成敌人。复盘页加「敌人注意到了」一栏列出本局触发的调整。

验收：空档案布点与原版逐项相同；同档案 + 同种子布点相同；偏移不超上限；首局/教程不触发；模拟 5 局「只走东门 + 每次闪光」后第 6 局东门权重上升且有提示事件。

---

## S5 回放系统（死亡回放 + 全局自由视角）

### S5.1 方案

录**状态快照**（每个对象的状态 + 关键事件），回放时由不带逻辑的「木偶」照着摆；不录输入重新模拟（物理与 GDScript 浮点运算不保证一致）。

### S5.2 数据

拟建 `scripts/replay/`：`replay_recorder.gd`（autoload `ReplayRecorder`）、`replay_player.gd`、`replay_puppet.gd`，场景 `scenes/replay/replay_view.tscn`。

- **头**：格式版本、commit、地图 ID、关卡种子、难度、S4 权重表、对象清单。
- **采样**：固定 30 Hz（每 2 个物理帧）：角色位置、yaw、瞄准、姿态、AI 状态、武器、动画状态 + 时间；生产版敌人录 `humanoid_rig.gd` 的**关节结果**而不是驱动参数；Skeleton3D 角色在布娃娃期间录 15 根物理骨；门开度变化时写；刚体只录醒着的；投掷物存在期间录。量化：位置 1 mm（int32）、角度 16 位。
- **事件流**：开火（起点、方向、命中点、对象、部位）、受伤、死亡、玻璃碎、血迹（`Effects.blood` / `death_blood` 的参数）、爆炸、门操作、关键 `SoundBus` 声音、拾取、喊话。
- **关键帧**：每 5 s 一份完整快照，含持久效果清单（血迹、已碎玻璃、尸体姿态、门开度）。
- **体积**：30 对象 × 30 Hz × 40 B ≈ 36 KB/s，15 分钟约 30 MB；`FileAccess.open_compressed` 压缩，后台线程写盘。

### S5.3 接入约定

- 每个可回放对象实现 `replay_id()`、`replay_capture() -> PackedByteArray`、`replay_puppet_scene() -> PackedScene`。运行时生成的东西（碎片、投掷物、血迹）只靠事件重建。
- **新系统的完成定义加一条**：有回放实现 + `replay` 套件里有它的往返测试。

### S5.4 木偶

只有模型、骨架、特效；不挂 AI、导航、物理、命中脚本，**不向 `SoundBus` 发任何事件**。位置线性插值、旋转 slerp；动画按记录 seek。事件触发表现（枪口火光、曳光、血迹走 `Effects` 同一套代码、玻璃碎片重新模拟一次，只求外观相近）。回放场景与游戏世界隔离，音频走单独总线。

### S5.5 死亡回放（先做）

内存中保留最近 8 s 环形缓冲 + 起点前最近关键帧，不写盘。玩家死亡 → 冻结世界 → 从死前 6 s 播放：默认击杀者头部视角，最后 1 s 慢放到 0.25×（先复用 GameManager 现有慢动作，待核），可切玩家视角/肩后；叠加击杀者发现你的时刻（E2）、命中部位。设置项：关闭 / 仅击杀者视角 / 完整。

### S5.6 全局自由视角（第二步）

整局写盘 `user://replays/<日期>_<地图>_<种子>.vbreplay`，保留最近 10 份，可降到 20 Hz。镜头：自由飞行、跟随任一角色、楼层剖面（隐藏上层楼板）。时间轴：暂停、0.25×–4×、逐帧、拖动、事件标记。拖动：回到最近关键帧 → 清空并恢复持久效果 → 快速重放事件到目标时间（只重建持久效果，跳过声音粒子）→ 正常播放。

### S5.7 顺带用途

开发版出错（`timeout_map_sync`、导航原生报错）时自动把最近 30 s 落盘，放到 `docs/qa/` 对应日志旁；S4 统计与复盘路线图直接读回放事件。

### S5 验收

往返误差：位置 < 2 mm、角度 < 0.1°；固定种子 60 s 交战回放与原局逐采样帧一致，事件数量与时间戳一致；回放期间 `SoundBus` 收不到木偶事件、游戏内 AI 状态前后不变；随机拖动 50 次后持久效果与顺序播放一致；30 对象录制主线程 < 0.3 ms/帧；15 分钟文件 < 10 MB。

---

## S6 体验增强清单（低成本、高收益）

> 「现状」列来自上面实际读过的文件；标「待核」的是没读到实现、只看到线索的。**已有的只做增量，不重写。**

### 第一梯队

| # | 内容 | 现状 | 增量做法 | 验收 |
| --- | --- | --- | --- | --- |
| 1 | 敌人喊话 | 已有程序合成的无线电式音色 `voice_contact/flank/reload/man_down/confirmed` 和 `alert_share` 信号；没有可辨识的台词 | 状态切换时触发台词：起疑「谁在那？」、交战「门口！」、换弹、中弹、队友倒下、投降求饶；每类 3–5 条随机（用敌人自己的种子 RNG）；开发期 TTS 占位 + 字幕；喊话同时 `SoundBus.ping(SHOUT)` | 每类状态切换都有台词；同类 4 s 内不重复；字幕最坏文案不溢出 |
| 2 | 房间混响 | 没看到混响总线；枪声已有近/远两版 | 每个房间（`rooms.gd`）按体积/材质设混响预设（卫生间、客厅、走廊、室外 4 套），玩家所在房间决定 SFX 总线上 `AudioEffectReverb` 参数，切换 0.3 s 平滑 | 进出房间参数切换无爆音；室外无混响尾 |
| 3 | 枪口闪光照亮 | 工程规范提到「不再给枪械叠加永久补光或双份枪口灯」，说明已有枪口灯，待核 | 先核对现有枪口灯时长/范围；只在缺失时补一个约 0.04 s 的 `OmniLight3D`，不投阴影；**不得出现双份** | 每发只有一个枪口光源；黑暗房间截图可见照明 |
| 4 | 命中反馈 | 已有 `hit_marker`、`kill_confirm`、`hit_confirmed(killed)`、`player_damaged(hp, from_pos)`（HUD 方向指示） | 只补爆头专用音和标记，`hit_confirmed` 加状态字段而不改参数顺序（或另加信号）；受击镜头轻微后仰 | 爆头/普通/击杀三种反馈可区分；原信号监听方不受影响 |
| 5 | 按材质弹着点 | 有 `pen_mat` 穿透材质 meta 与 `Effects` 统一入口，弹孔/粉尘现状待核 | 按表面材质选弹孔贴面、粉尘/木屑、命中音；弹孔环形复用设上限；与 S2 共用材质表 | 四种材质反馈可区分；弹孔数不超上限 |

### 第二梯队

| # | 内容 | 现状 | 增量做法 | 验收 |
| --- | --- | --- | --- | --- |
| 6 | 门缝下的光和影子 | `door-interaction-plan.md` 3.3 规划了「门缝指示光」（可读性用，不同概念） | 门后房间有灯时门下 0.12 m 缝漏光；门后 1.5 m 内有人移动时用遮挡光或影子贴片晃动；不改 `GAP_BOTTOM` | 有人走过门后时门缝光变化可见；无人时不变 |
| 7 | 可开关的灯和电器 | 有 `prop_light.gd`、`prop_tv_fx.gd`、`prop_broadcast.gd`（视觉效果），交互待核 | 用 S1 接口做开关；电视/收音机持续发低强度噪音，在 E1 听觉里掩盖玩家脚步（掩蔽规则写进 `hears.gd`，不进 `SoundBus` 表） | 开电视后同距离蹲走不被听见；关灯后光照变化正确 |
| 8 | 低血量与闪光感官 | 已有 `heartbeat`、`flash_ring` 音效，触发与后处理待核 | 低血量：主总线低通 + 心跳 + 暗角；闪光后：耳鸣与声音逐渐恢复（低通截止频率 3 s 回升） | 阈值上下切换正确；恢复后总线参数回到原值 |
| 9 | 脚步与弹壳按材质 | 脚步已完成（`step_*`、`step_gain`）；`casing_drop` 只有一种 | 只补弹壳按地面材质的 2–3 种音色；地毯 `fabric` 倍率是否下调交制作人决定 | 弹壳落木地板/瓷砖/地毯音色不同 |
| 10 | 搭档回报 | 已有 `buddy_engage/hurt/down/ack/hold` | 补「房间安全」「发现敌人，在左边」「发现平民」台词，与第 1 项共用台词系统 | 清房后 1 s 内回报；不与玩家指令确认音重叠 |

### 第三梯队

| # | 内容 | 现状 | 增量做法 | 验收 |
| --- | --- | --- | --- | --- |
| 11 | 复盘评分 | 已有 `run_finished(result)`、成就系统、「B 档分数线」（`objective_director.gd` 注释） | 结算补命中率（已有 `stats_shot_fired/hit`）、爆头率、清房用时、平民伤亡、投降数；有 S5 时从回放事件算 | 结算字段齐全；旧字段不变 |
| 12 | 每局随机变化 | 有种子与 `scenarios.gd` 静态表，随机范围待核 | 在关卡数据里声明可随机项：锁门集合、物证位置、平民有无、少量布点变体；全部走关卡种子 | 同种子结果相同；不同种子至少 3 项不同；不新增全局 `randf()` |
| 13 | 证据与线索 | 已有 `evidence.gd`、`evidence_need` | 加带文字内容的线索物（纸条、照片、手机），拾取后在简报/复盘可读，承载剧情 | 拾取后文字可查看；计数与 `evidence_need` 一致 |
| 14 | 喊话威慑 | 已有 `deterrence.gd`、`intimidation` 套件、`enemy_surrendered`、`surrender` 音效；是否已有喊话键待核 | 先读 `intimidation-plan-2026-10-12.md`；若没有喊话键，加一个触发威慑判定的键，结果仍只由 deterrence 规则表决定，喊话本身发 `SoundBus.SHOUT` | 威慑分数只来自 deterrence 表；`intimidation` 原断言不变 |

建议先做 1 → 2 → 3（核对为主）→ 4 → 5，约 3–5 个切片，基本只碰音频与表现层。

---

## 新套件（拟建，最低检查数开工时定）

`interact`、`door_state`（并入 door 规划的 verify 新增项）、`props_physics`、`glass`（增量）、`ragdoll`、`director`、`replay`、`feel`（S6 结构断言）。

## 不做 / 推迟

- 在线强化学习；运行时重烘焙导航；门的 tween / RigidBody / HingeJoint 化（door 规划第 6 节；S1.4 替换方案同样不用这三种做法）。
- 在 PR23/PR25/PR24 的 Draft 分支上实现本规划任何一项。
