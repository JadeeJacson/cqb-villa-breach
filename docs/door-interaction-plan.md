# 门交互优化规划（V5.4 第四张图动起来之前的最后窗口）

> 状态：**规划**（不直接动代码）。
> 适用版本：`scripts/world/door.gd` 已 V5.2 / V5.3 收口，新增 `motel_builder.gd` 即将把门的总规模从 13/10/22 推到 22/7 把锁。
> 范围：`scripts/world/door.gd` + `scripts/player/player.gd`（仅门分支）+ `scripts/core/event_bus.gd`（仅新增信号）。
> 不动：`scripts/ai/enemy.gd`（并行热点，`enemy.gd` 1723 行 + 商场图刚加了 27 行）、`scripts/weapons/*`（另一波在改武器命中签名）、`scripts/world/*_builder.gd`（builder 各自并行）。
> 与现有文件的契约：
> - `ACHIEVEMENTS.md` 第 6 节「并发出冲突」明确点了 `door.gd` 是第 2 波 L1 埋点的可动文件之一；
> - `docs/new-map-plan.md` 第 3 节写了旅舍图的关键命题就是「门成为主循环」，22 樘门同时是活的会持续压 `ai_clear_way()` 与 `doorway_occupied()`，所以这一波优化必须为它铺路，不能等到 builder 写完才发现缺口。

---

## 1. 现状盘点（已经做对的事）

门的物理 / 几何 / 声音 / AI 协调已经到了一个相当完整的版本（`door.gd` 493 行 + 头注释），5 种玩家入口 + 4 种 AI 入口 + 锁门 / 破锁 / 门缝投掷已经覆盖了所有常规打法。**不要为了优化把以下已对的东西改坏**：

| 已对的事 | 位置 | 优化的对应做法 |
|---|---|---|
| 5 种玩家入口：点按 / 按住 / 推 / 拉 / 双击 + C+F 低姿观察 + 缝里丢闪光 | `door.gd:217/228/241/332/355/363` + `player.gd:223-264` | 只补 HUD 提示与可读性，不动语义 |
| 双侧摆向（推 / 拉）现场决定 | `door.gd:167/172/176` | 不动 |
| 锁门逐脚累加 + 末档必开（KICK_ODDS = [0.12,0.22,0.32,0.45,0.62,1.0]） | `door.gd:32/371/419` | 只在玩家侧补一个「还差几脚」的可见进度；不动概率 |
| AI 推开 / 关闭 / 踹门 / 破锁四入口 + 半开关门先关回来再开 | `door.gd:268/288/419/394` + `enemy.gd:1616-1641` | 不动 `enemy.gd`；只考虑给 `Door.ai_clear_way` 加一个「对面有人 / 玩家卡住 / 跳过」的友好返回 |
| 门缝出手点 `gap_slot(from)` + 投掷物自动走缝 | `door.gd:479` + `weapon_manager.gd:205-209` | 不动 API，只补「缝宽度小于弹径就拒绝」一条防线 |
| 子弹穿透：木门 pen 20 / 木墙 22 / 薄隔墙 26 | `door.gd:129 set_meta("pen_mat", "wood_door")` + `weapon.gd:336/443` | 不动数值；只把穿透事件做成信号，给 ACHIEVEMENTS.md C 组的 `pierce` 埋点 |
| `unlock_how` 现成记录「踹开（第 N 脚）/ 霰弹破锁 / AI 踹开」 | `door.gd:403/406` | 给它补一个 static 累加器，做 C 组 `door_kicker` / `breacher` 埋点 |
| `doorway_occupied()` 在 0.42m 球 + mask=2\|8 | `door.gd:300` | 不动 |
| 弹壳与掉落道具能被门板接住 | `effects.gd:383/518 collision_mask = 1 \| DOOR_LAYER` | 不动 |

---

## 2. 已识别的短板（按"会咬人 / 不会咬人"分）

### 2.1 立刻会咬人的（旅舍图 22 樘门 + 7 把锁一落地就出事）

**S1. 门没有事件总线**
`_unlock()` 在 `door.gd:406` 改了 `locked=false` + 写 `unlock_how`，但没有 emit 任何信号。
后果：
- 成就系统的 C 组（`door_kicker` / `breacher`）必须自己写 static 累加 —— 与 ACHIEVEMENTS.md §6「L1 埋点」直接冲突（achievements.gd 不能依赖 door.gd 内部的 static）。
- HUD 想画「锁开了！」飘字、敌人想听见「门被踹开」做警觉（区别于「门被推开」），现在都得在 Door 里手动接 callback。
- 旅舍图 7 把锁的破锁反馈如果不集中起来，每个 builder 都得自己写一遍 → 不可维护。

**S2. `ai_open` 不挡人**
`door.gd:419` 的 `ai_open(from)` 直接开干，没有像 `ai_close` 那样先调 `doorway_occupied()`。
后果：
- 玩家卡在门口（背身 / 蹲下 / 装弹），AI 仍会推门把人撞飞或钉在门框上。
- 旅舍 22 樘门里若有两扇面对面、洞口间距 < 2m，「AI 推门撞飞对面 AI」就是 100% 复现。
- 注意：`enemy.gd:1616` 的 `ai_clear_way` 调用路径里也只判状态、不判人 —— 这是双层漏。

**S3. AI 不会在「半开缝」上做出"读缝"动作**
`ai_clear_way()` 已经能在 28° 缝时关回来再开（`door.gd:282`），但**没有任何信号告诉"这扇门刚刚被玩家留了一条缝"**。
后果：
- 旅舍图的语义：玩家可以留 28° 缝丢闪光弹（V5.0 的核心卖法），AI 应该「看到缝、停顿、警戒」。
- 现在 AI 看到「缝」的反应是「关回来走人」—— 等于把玩家的偷袭机会废掉了。

**S4. 门的视觉状态对玩家不可读**
门只画了「开度 = rotation.y」。在 3m 之外玩家分不清「半开」与「全开」，分不清「关着」与「锁着」。
后果：
- 旅舍图 22 樘门、很多扇远距离开关（院子远端看客房门），玩家完全靠听声判断 → 成就系统 C 组 `silent_entry` 没法量化（无声开门的标准之一是"门原本是关的"，但玩家看错了反而会重开一次门 → 出声 → 拿不到成就）。
- HUD 提示只能提示准心里那一扇，远处的门依然黑箱。

**S5. 门没数字状态**
`Door` 类的 `is_open` / `is_closed` / `is_cracked` 都是 bool，UI 想画「28% / 100%」的进度得自己跑 `open_frac`。
后果：
- 成就 `door_kicker` 的 HUD 飘字如果想显示「还差 1 脚」，得让 Door 暴露 `_kicks`（`door.gd:64`）—— 当前是 var 但语义是内部状态，没有注释告诉别人它就是给 HUD 看的。
- HUD 端不会直接读 `_kicks`（这是下划线开头），要么改注释要么加 getter。

### 2.2 现在不咬人、但旅舍图之后必咬的

**S6. `crack_open` 与 `peek_open` 的开度区间互斥**
`CRACK_ANGLE=28°` / `PEEK_ANGLE=18°`，玩家蹲着按 F 会开 18°、站着按 F 会开 28°。
后果：低姿观察（C+F）只能看到门下缝，看不到门把手周围。旅舍图没有院门外的窥视需求可以不修，但要塞门（24 扇窗、窥视是主线）就缺了「站着从 28° 缝里看门把手 / 门牌」的语义。

**S7. 双开门没有协作**
`mall_builder.gd:445-446` 用两扇门 `open_sign=±1` 镜像，但 Door 自身不感知「我的同伴是另一扇门」。
后果：玩家推一扇门，另一扇门不会"让位"（其实也不会挡，因为 mirror）。但在声音层面，「推一扇 vs 推两扇」的音效现在是两次独立 push 声，听感失真。

**S8. 门被破锁后的"残骸态"没有**
`breach()` / `kick()` 后直接 `FULL_ANGLE` 甩开，门还是一扇完整门。
后果：旅舍图的 `breacher` 成就（霰弹破锁 ≥3）如果想做「门板爆裂、木屑飞溅」演出，得自建 —— 不属于本轮规划范围，但要在文档里写出来让下一波知道。

**S9. 门没"被打穿"事件**
`weapon.gd:368 _penetrates()` 判出来了，但 Door 自己不知道「我这一发挨了一枪」。
后果：`pierce` 成就只能由 weapon 那一侧埋点 —— 不是错，但是埋点路径分裂了。

### 2.3 真正的边缘问题（写出来防误解，不修）

- **`hold_open` / `hold_stop` 看似死代码**：实际 `verify.gd:2848` 在用。它们是 verify 用的接口，不是玩家用的 —— 注释里要写明。
- **`push_open()` 是 `is_open ? close : swing_open` 的合并**：玩家侧没用，但语义上是对的，留着。
- **`restore_to()` 是 verify 专用**：`door.gd:137` 是测试 fixture 重置用的，写在那一行注释里 —— 已写明，无需改。

---

## 3. 优化方向（按"代价低 + 风险小 + 收益大"排序）

> 每条都标明：**做不做**、**改什么**、**Owner 文件**、**不动什么**、**接受标准**。
> Owner 标记：D = door.gd, P = player.gd, E = event_bus.gd, V = verify.gd。

### 3.1 【必做 / 1 周内】给 Door 加事件总线 —— 解锁全部 C 组成就埋点 + HUD 飘字

**Owner**：E + D + V。
**改动**：
- `event_bus.gd` 新增四条信号：
  - `door_kicked(door: Door, kick_index: int)` —— 踹了一脚（第 N 脚），`N<KICK_ODDS.size()` 时为「未开」，等于时为「开」
  - `door_breached(door: Door)` —— 霰弹破锁（`breach()` 调用点）
  - `door_state_changed(door: Door, old_a: float, new_a: float)` —— 开度变化 ≥ 5°（节流，避免被推门时刷爆）
  - `door_shot_pierced(door: Door)` —— 子弹穿透了门板（weapon 那一侧在 `_penetrates` 返回 true 时 emit；Door 不自己 emit，避免与 `weapon.gd` 双发）
- `door.gd`：在 `_unlock()`、`kick()`、`breach()`、`close_door()`、`ai_close()`、`ai_open()` 末尾加 emit；开度节流由 `_physics_process` 内「上一次 emit 的开度」判断。
- `verify.gd`：新增 4 个 probe 断言（C 组成就埋点 + 门缝可读 + HUD 飘字触发）。
- **不动**：`enemy.gd` / `weapon.gd` / `*_builder.gd`。

**接受标准**：
1. headless `verify.gd` 在 `_tick_door` 阶段挂一次 `door_state_changed` 监听器，跑过踹门 / 破锁 / 关上一轮，断言收到 ≥ 3 条。
2. `enemy.gd` 不变，但 `enemy.gd:1622` 的 `match d.ai_clear_way(...)` 仍能正常返回 `&"open"` / `&"close"` / `&"kick"` —— 旧契约不破。
3. 成就 `door_kicker` / `breacher` 在 `_check_career()` 末尾能查出本局计数 ≥ 1（不再依赖 door.gd 内部 static）。

### 3.2 【必做 / 同周】`ai_open` + `ai_clear_way` 加人挡判定

**Owner**：D + V（enemy.gd 不动）。
**改动**：
- `door.gd:419 ai_open(from)` 入口加 `doorway_occupied()` 检查 —— 与 `ai_close`（`door.gd:291`）一致的护栏。
- `door.gd:268 ai_clear_way(from)` 在返回 `&"kick"` 之前也查一次（踹门是人挡不住的，但**踢到对面 AI 身上**是事故）。
- 不让 `ai_open` 返回新字符串：仍按 `&"open"` / `&"kick"` / `&"close"` / `&"none"` / `&"busy"` 五种。门口有人时把 `&"open"` 改成「先静一帧再试」（用 `_reopen_cd` 字段，控制 ≤ 0.4s），这才是 AI 行为而不是接口变。

**接受标准**：
1. verify 新增场景：玩家站在洞口（docking 到门 0.0m）+ AI 在对面，AI 撞门 0.5s 内 `doorway_occupied()==true`，然后等玩家离开 → 0.4s 后 AI 才推门。
2. 旧契约 `_check_door_ai()`（`verify.gd:3075-`）不破：现有 5 条断言全部继续绿。

### 3.3 【必做 / 同周】门视觉可读：远距离加「门缝光柱」+ 锁门标记

**Owner**：D + V。
**改动**：
- `door.create()` 里：门板顶部加一盏「门缝指示光」—— 一条长 0.04m × 0.04m × `GAP_BOTTOM` 的发光条，**仅当 `_a < CRACK_ANGLE` 时**才显示，emission 强度 0.8，颜色随 `locked` 而变（普通=暖白 0.95，锁住=橙红 0.7）。
- 锁门标记升级：现在 `door.gd:118-125` 是贴在门锁位置的小铁片 —— 加一行「铁片顶端 0.05m 上方再悬一个 0.03×0.03×0.03 的发光小立方」（不是粒子），locked=true 时 emission 0.6，否则 visible=false。
- `Effects.mat()` 加一个 `emissive_only` 旁路：emission 字段全用 EnergyUnit 0.5~1.5 之间，不参与光照贡献 —— 远处也能看清。
- **不动**：碰撞盒大小、门板颜色、铰链位置（这些都是 verify 测过的）。

**接受标准**：
1. verify 新增：每扇锁门的金属标记 `visible==true`，每扇非锁门 `visible==false`。
2. 门缝光柱在 `_a=0` 时 visible，旋转到 `CRACK_ANGLE+1°` 时 visible==false（动画过渡用 `_a` 阈值即可）。
3. 视觉效果不增加 draw call 上限：`perf_probe.gd` 的 F3 读数变化 ≤ +5%（光柱只有 1 个 MeshInstance3D，标记只 1 个，**关卡门数 22** 时是 +44 个，是可接受量）。

### 3.4 【必做 / 同周】HUD 提示：「踹了几脚 / 还差几脚」+「缝里能丢东西」

**Owner**：P + V（hud.gd 不动，下一波再碰）。
**改动**：
- `player.gd:545-552` 的 `current_interact_text`：当准心里的门 `locked && _kicks > 0` 时，把「V 多踹几脚会开」改成「V 再踹一脚（剩 N 脚必开）」，N = `KICK_ODDS.size() - _kicks`。
- 当 `is_cracked()` 时，在提示尾追加一句「缝宽 Xm」—— X 取 `gap_slot(cam.global_position)["slot_m"]`，保留 2 位小数。
- `gap_slot` 返回的 `slot_m` < 弹径（手雷 0.06 / 闪光 0.06）时改成「缝太窄，丢不进去」。
- **不动**：HUD 控件布局、字号、颜色（这是 hud.gd 的事）。

**接受标准**：
1. verify 新增：mock 一把 `_kicks=2` 的锁门，`player.current_interact_text` 含「剩 4 脚必开」。
2. mock 一条 `CRACK_ANGLE - 1°` 的缝，`player.current_interact_text` 含「缝宽 0.13m」（精确到 cm）。

### 3.5 【选做 / 视旅舍图时间窗决定】双开门协作 + AI 读缝停顿

**Owner**：D（仅 +30 行代码）。
**改动**：
- `Door` 加 `var partner: Door = null` —— Door.create 不变，builder 自己在两扇镜像门后 `d_a.partner = d_b; d_b.partner = d_a`。这是 builder 层的约定，Door 不感知（减少 API 面）。
- 「读缝停顿」是 `enemy.gd` 的事 —— **本规划不动**。写在这里让 enemy 那一波知道：Door 已经在 `ai_clear_way` 的返回值里加了一个 `&"peek"` 分支（`door.gd:268` 的 switch），enemy 可以接这个分支做「停顿 0.8s + 警戒」。
- **不动**：enemy.gd / ai_clear_way 的旧返回值。

**接受标准**：
1. verify 新增：两扇 mirror 门的 `partner` 互指；调 `d_a.swing_open()` 后 0.5s 内 `d_b.is_open` 仍为 false（不传染，因为是两个独立门）—— 这条是契约，**不是 bug**。
2. `ai_clear_way` 仍只返回 5 种字符串，没有破坏 enemy.gd 的 match。

### 3.6 【不做 / 留给下一波】门残骸态 / 爆裂木屑 / 远距离 HUD 标签

写在这里防误解，不修：
- 门被破锁后的残骸态（碎板 + 碎锁）是 `breacher` 成就的"演出"需求 —— 但演出属于 V5.4+ 的「视觉反馈强化」范围，本轮不动 door.gd。
- 远距离 HUD 标签（mini-map 上的「锁 / 闭 / 28%」）属于 hud.gd 的 4 期（ACHIEVEMENTS.md §6 第 4 波），本轮由 hud.gd 那边接 `door_state_changed` 信号即可，Door 端只负责发信号。

---

## 4. 阶段路线图（与 ACHIEVEMENTS.md §6 对齐）

| 阶段 | 范围 | Owner | 依赖 | 验收 |
|---|---|---|---|---|
| **W1·D1-D2** | 3.1 Door 事件总线 4 条新信号 + door.gd 末 emit | D + E | 无 | verify 新增 4 条 emit 断言 |
| **W1·D3** | 3.2 `ai_open` + `ai_clear_way` 加人挡 | D | 无 | verify 新增 1 条 ai_clear_way 阻塞断言 |
| **W1·D4** | 3.3 门视觉可读（光柱 + 锁门标记） | D | 无 | verify 锁门标记 + 缝光柱 2 条 |
| **W1·D5** | 3.4 HUD 提示「剩 N 脚 / 缝宽」 | P | 3.1 完成（依赖信号） | verify 2 条 mock 文本断言 |
| **W1·D6-D7** | 跨图回归（别墅 + 北仓 + 商场 + 旅舍 builder 已存在的部分） | V | 全部 | 全 507 旧 + 9 新 = 516 项全绿，退出码 0 |
| **W2·** | 3.5 双开门 partner + ai_clear_way `&"peek"` 占位 | D | 3.1（信号已通） | verify 2 条契约断言 |
| **W2·** | HUD 飘字 / mini-map 标签接信号 | (hud.gd 那波) | 3.1 | 跳出本规划范围 |
| **W3+** | 残骸态 / 爆裂木屑 | (V5.4+ 视觉波) | 3.1 | 跳出本规划范围 |

每一阶段退出前必须 `git stash` 后跑 2~3 轮基线（避免「我改坏了还是时序抖动」混淆；这是 `enemy.gd` 那条 v5.3 的教训，本规划沿用）。

---

## 5. 互相冲突的边界（防止撞车）

> 这里把「谁的领地 / 谁的热点」画清楚 —— 并行 agent 在动 enemy.gd / weapon.gd / hud.gd / achievements.gd，**本规划不碰它们**。

| 文件 | 谁在改 | 我能不能动 | 备注 |
|---|---|---|---|
| `scripts/world/door.gd` | **本规划** | ✅ 主要修改目标 | 改完每条 emit/接口同步到文档头注释 |
| `scripts/player/player.gd` | enemy 那一波在改（影响不多） | ✅ 仅限 `current_interact_text` 那一段（行 545-552） | 用 `git diff player.gd` 跑一次再改 |
| `scripts/core/event_bus.gd` | achievements 那一波在加 run_started/run_finished 订阅 | ✅ 仅限「在 # ---- 门 / 世界侧 ---- 」块下追加 4 条 | **不能重排已有信号的顺序**（成就那边在按位置 grep） |
| `scripts/ai/enemy.gd` | **并行热点** | ❌ 不动 | 3.5 的 `&"peek"` 是 Door 端的占位，等 enemy 那边接 |
| `scripts/weapons/weapon.gd` | 武器签名那一波 | ❌ 不动 | 3.1 的 `door_shot_pierced` 由 weapon 那边 emit（Door 不自己 emit） |
| `scripts/ui/hud.gd` | HUD 4 期 | ❌ 不动 | 接 `door_state_changed` 是 hud.gd 的事 |
| `scripts/core/achievements.gd` | achievements 那一波 | ❌ 不动 | 接 `door_kicked` / `door_breached` 是 achievements.gd 的事 |
| `scripts/world/{level,depot,mall,motel}_builder.gd` | 各自 builder | ❌ 不动 | 3.3 的「锁门标记 visible」是 Door 内部行为，builder 无感 |
| `tests/verify.gd` | **本规划** | ✅ 仅在 `_tick_door` 之后、`Step.MANTLE` 之前插 | 不动旧的 _door_stage 0~12 |

**给并行 agent 的提示**（写在文档里，方便他们 grep）：
- 我会新增的 4 条 signal 是 `door_kicked` / `door_breached` / `door_state_changed` / `door_shot_pierced`，命名上是 `door_*` 风格 + 已有 signal 的位置（在 `event_bus.gd` 的「世界 / AI 侧」块下面）。
- 我不会改 enemy.gd:1616-1641 的任何一行 —— 3.2 的 `ai_clear_way` 改在 door.gd 这一侧，enemy 那边不需要改。
- 我不会改 weapon.gd:336/443/367 的穿透表与判定 —— 3.1 的 `door_shot_pierced` 让 weapon 那边 emit，Door 端不重复 emit。

---

## 6. 不要做的事（明确拒绝 / 推迟 / 留给下一波）

- ❌ 不重写门的物理模型：现在 `StaticBody3D + BoxShape3D`（`door.gd:78-89`）已经覆盖「挡视线 / 挡子弹 / 挡弹壳」三条，RigidBody3D 化不会带来任何新体验。
- ❌ 不引入门轴 `HingeJoint3D`：v3.6 之前试过，AI 会被自己的力互锁；这条已经在 door.gd 头注释里写明了。
- ❌ 不动门宽 / 门高 / GAP_BOTTOM / PANEL_HEIGHT：0.12m 门下缝是 HUD 提示与探头的硬契约（`verify.gd:2309` 的 `_check_lean_pose` 在用），动了会破回归。
- ❌ 不动 KICK_ODDS 数值：玩家口径「可能 2 次到 6 次」就是这组数。
- ❌ 不给门上 tween / shader：手写 `_physics_process` 推角度是这条系统的核心 —— 用了 tween 反向：seek 速度不可控，AI 的 `is_busy` 检查就废了。
- ❌ 不动 `gap_slot()` 的返回字段名（`at` / `dir` / `slot_m`）—— weapon_manager.gd:205 在用。
- ❌ 不把门轴做成可破坏 RigidBody3D：上一版（v2.x）这么干过，AI 把门板撞得满屋飞，verify 那条「门挡路径」必红。
- ⏸ 残骸态 / 爆裂木屑 / mini-map 标签 / 远距离 HUD：留给 V5.4+ / hud.gd 4 期。

---

## 7. 验收汇总（本规划交付时的可证伪条件）

跑完本规划后，下面每一项都必须为真。**任何一项不通过则本规划不算完成**，回炉对应阶段。

1. `verify.gd` 在 507 旧项基础上新增 ≥ 9 项，总数 ≥ 516，headless 连跑 3 轮全绿，退出码 0。
2. `door.gd` 头注释的「5 种开法 / 4 种 AI 入口 / 信号清单」与代码完全一致，注释里要列出本规划新增的 4 条信号。
3. `enemy.gd` 在 1616-1641 区间 `git diff` 为空（证明 3.2 没有反向传染）。
4. `weapon.gd` 在 336/367/443 三处 `git diff` 只动「emit door_shot_pierced」一行（不是重写穿透表）。
5. `event_bus.gd` 新增的 4 条信号在「世界 / AI 侧」块下，位置不与已有 `enemy_rebelled` / `hostage_died` 等冲突。
6. `_door_stage 13` 在 verify 里被新增，且只检查「Door 端发了 ≥ 4 类信号 + 收到 ≥ 1 条 `door_state_changed`」—— 不再依赖 `_door_in_hand` 这种老路径。
7. motel_builder.gd（即将被 builder 那一波写）落地时，本规划的 22 樘门 / 7 把锁不需要再改 door.gd。
8. 任何 commit 必须先 `git diff <file>`，对碰过并行热点的文件做最小变更。`git add -A` 不允许（_scratch / .workbuddy 是 untracked，会一起进）。

---

> 维护规则：本文件改动只能新增条目，不能删改既有承诺的「不动」列表。
> 每完成一个阶段，在第 4 阶段表对应行的「验收」列追加实测基线值（断言数 / 退出码 / 关键量）。

---

## 追记（2026-10-19）：门系统替换进入复审

制作人认为现有门在游戏中效果一般，考虑更换。第 6 节「不做」列表**不删改**，但其中与 `GAMEPLAY-SYSTEMS-PLAN-2026-10-19.md` S1.4 替换候选冲突的条目（AnimatableBody3D 门扇、滚轮开度、每门洞独立导航区）进入复审，以 `producer-decisions-2026-10-19.md` 第 1 条为准。第 6 节记录的 tween / RigidBody / HingeJoint 三条失败教训继续有效。批准之前，门相关工作仍按本文件 3.1–3.5 增量进行。
