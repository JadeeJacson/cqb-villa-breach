# 成就系统（第 1 波已落地 · 第 2 波待做）

> 状态：**第 1 波已落地并实测**。四个方向性问题由制作人 2026-10-09 拍板（见 §7）。
> 落地范围 = 零埋点 + L1 里不需要埋点的那部分，共 **29 条**成就（§8 有实测数字与证据）。
> 第 2 波（L1 埋点：门/投掷/手电/近战/反水/断腿）与依赖 L2 的 2 条仍在计划里，见 §6。
>
> 落地后目录总数变成 **44 条**（29 已落地 + 13 第 2 波 + 2 推迟）：比原计划多一条，
> 因为「拳拳到肉」拆成了两张牌 —— 第 1 波先把名字改成它判据的字面意思（「一枪未开」），
> 真·近战那张（近战击杀 ≥1）等第 2 波的计数落地。
>
> 写成独立文件而不是并进 `README.md`，是因为 README/verify/event_bus/hud 等文件正被并行 agent 改
> （商场图、新枪、潜行、交战 AI）。README 里那一节只写摘要，细节在这份。

---

## 1. 结论先行

游戏里**已经有一半成就系统了**，只是没长成体系：

| 已有的东西 | 位置 | 现状 |
|---|---|---|
| 8 枚徽章 + 判据 | `game_manager.gd:242` `badges(won)` | 结算屏展示，纯字符串数组 |
| 徽章收藏（累计次数） | `game_state.gd:92` `career["badges"]` | `apply_career()` 里按名字计数 |
| 装备解锁（真门槛） | `game_state.gd:96` `UNLOCKS` | 抑制器←收齐物证；三倍镜←A级以上且人质零伤亡 |
| 生涯档案一行文本 | `game_state.gd:384` `career_text()` | 主菜单 `_loadout_line` 显示 |
| 结算屏展示位 | `results.gd:121-131` | `⚡ 徽章` 一行 + `★ 解锁 …` |

所以成就系统该做的是**把 `badges()` 从"结算时顺手 append 字符串"升级成一张带 id 的目录表**，
再往上加内容 —— 而不是另起第二套并行的荣誉系统（README:166 本来就把那 8 枚叫「成就徽章」）。

三条设计约束（沿用这个项目已有的纪律，不是新规矩）：

1. **判据必须是纯函数**：`Achievements.evaluate(result) -> Array[String]`，输入只有结算字典和累计计数。
   这样回归测试能直接喂数字问"这局该给哪几块牌"，不用真打一局。现有 `UNLOCKS` 的 `has: Callable` 已经是这个写法（`game_state.gd:98`），照抄。
2. **成就只发荣誉，不改平衡**：不进 `rank()` 的分数线、不动 `UNLOCKS` 门槛、不设难度门槛
   （README:536 已定过"难度是想多硬，不是配不配"）。要发奖励就发**称号**，见 §5。
3. **零埋点优先**：能用现成 `result` 字段做的排第一波；要新加信号/计数器的排第二波；
   要改伤害归属（哪把枪杀的）的排第三波，因为它动的正是并行 agent 手里的 `weapon.gd`/`enemy.gd`。

---

## 2. 先挑三条现成的错（成就系统要建在这上面，得先把它踩的地面弄平）

### 2.1 「闪电战」写死 150 秒，V5.0 起就与分数线脱钩了

`game_manager.gd:252`：`if elapsed < 150.0: list.append("闪电战")`。
而用时上限 V5.0 已改成按图查表（`missions.gd`）：别墅 `170/230/300`、北仓 `120/165/215`、商场 `80/120/170`。

后果是**方向反了**：别墅的 S 要 <170s，而闪电战要 <150s（比 S 还难）；商场的 S 只要 <80s，闪电战 <150s（比 B 还松）。
**最快的一张图反而最轻松拿到"快"勋章。** 判据必须改成相对量：`elapsed < par[0] × 0.85`（或 ×0.8，数值待他定）。

### 2.2 「拳拳到肉」的判据和它的名字不是一回事

`game_manager.gd:250`：`shots_fired == 0 and kills > 0`。开一枪不算，所以**扔破片雷清全场也能拿到这块"拳拳到肉"**。
根因在下面 2.3 那类问题里：近战（`player.gd:179`）和手雷（`throwable.gd:79`）打伤害时都不带 `attacker`，
`Enemy.take_damage()` 的第 4 参数是 `null`，分不出"谁用拳头打死的"。

**修法（已定，走 L1 不碰伤害签名）**：`Player._melee()` 在 `enemy.take_damage(55.0, ...)` 之后当场问一句
这名敌人是不是已经死了（`Enemy` 的 `hp` / `state == DEAD` 都是现成可读字段），是就记一次近战击杀。
近战命中本来就有独家的 `EventBus.hit_confirmed.emit(false)`（`player.gd:181`，子弹走的是 `stats_shot_hit`），
所以"拳头落在那个人身上"这件事是能分清的 —— 不需要给 `take_damage` 加武器参数。

### 2.3 8 枚徽章里只有 1 枚被证明过能拿到

实测过：`grep` 整个 `tests/verify.gd`，只有「铁证如山」出现在断言里（`:4822`），其余 7 枚一次都没有。
"没断言"不代表拿不到，但**也不代表拿得到** —— 例如「不杀之战」要求 `arrests >= enemy_total`（12 人全铐走），
而 S 级只要求"铐走过半"；一局真能不能做到 12 人全戴铐，没有任何证据。
成就目录的每一条都该配一条"喂数字进判据"的断言（正向 + 一条反证），这是这个项目一直在做的口径。

---

## 3. 架构：新增 1 个 autoload，现有文件只加块不改结构

```
scripts/core/achievements.gd   ← 新。目录表 + 判据纯函数 + 生涯累计 + 自建提示层
project.godot                  ← +1 行 autoload
```

它自己订阅 `EventBus.run_started / run_finished`，因此不需要 `main.gd` 或 `game_manager.gd` 调用它。

**五处小改（4 个文件，都是往稳定位置追加，不重排现有代码）：**

| 文件 | 改什么 | 冲突风险 |
|---|---|---|
| `game_manager.gd` `_finish()` | result 里补 `mission` / `difficulty` / `variant` / `with_buddy` 四个字段（现在结算字典里**根本没有这四项**，跨图/跨难度成就无从判定） | 中（并行 agent 刚在 `_finish` 加了 `reason`） |
| `game_manager.gd` `badges()` | 内容迁进 `Achievements.CATALOG`，函数体改成一行委托，保留调用点不变 | 低 |
| `game_state.gd` | `career["ach"] = {id: 首次达成日期}`；`_load_settings`/`save_settings` 各 +1 行。旧 `career["badges"]` 里的 8 个中文名一次性映射进新 id（迁移函数，别丢收藏） | 低 |
| `results.gd` | 徽章那行下面追加"★ 新成就 …"（复用现成的 `fresh` 那段的写法 `:130`） | 中（并行 agent 加了 reason 分支） |
| `main_menu.gd` | 画廊面板 + 一个按钮 | **低（此文件无人改）** |

**弹窗提示不碰 `hud.gd`**：`hud.gd` 是并行 agent 改得最狠的文件之一（卡车倒计时 41 行）。
成就提示做成 autoload 自己的 `CanvasLayer`，取 **`layer = 25`** —— 现有层号是后处理 7 / HUD 10 / 主菜单 20 / 结算 30，
25 高于菜单、低于结算屏，不与任何一层同号（各层实际压不压得到准星与弹药数，属于要在窗口里看一眼的项）。
右上角滑入一条，4s 消失。它不需要 HUD 的任何配合。

### 观测成本分三档（决定分几波做）

- **L0 零埋点** — 现成 `result` 字段直接算：won / time / kills / arrests / surrenders / shots_fired / shots_hit / accuracy / damage_taken / headshots / executed / hostage_* / evidence_* / rank / daily。
- **L1 加一个计数或信号** — 只追加、不改现有签名：如 `enemy_rebelled(enemy)`、`throwable_detonated(kind, pos, thrower)`；或沿用 `Buddy.down_events`/`Buddy.revives`（`buddy.gd:42-43`，静态计数，**已经在跑，直接读**）、`Enemy.flush_throws`（`enemy.gd:125`）这类现成 static。
- **L2 改归属** — 需要知道"这一枪是哪把枪打的 / 这一击是拳头还是雷"：给 `Enemy.take_damage()` 末尾加可选参数 `weapon_id: String = ""`（默认值保证 4 处现有调用点一行都不用改），`_die()` 时把 `last_hit_weapon` 留给 GameManager。动的是 `weapon.gd`/`enemy.gd`/`player.gd`，**要等商场图落地后再做**。

静态计数的清零责任要写清：单局类成就在 `run_started` 里由 `Achievements.begin_run()` 记快照取增量
（现成先例：`Buddy.down_events` 跨局累加、回归靠它算整场总数，`verify.gd:5049`），生涯类直接吃累计值。

---

## 4. 成就目录（44 条 · 第 1 波已落地 29 条）

下面这张表是**计划原稿**，落地时 id 与判据有微调，改动都写在"落地状态"里（§8 有实测数字）。

"成本"列：L0 = 零埋点，L1 = 加计数/信号，L2 = 改归属。★ = 需要他窗口里亲自判"这算不算有意思"。
⛔ = 依赖 L2 或正落在并行热点文件里，**本轮不做**（推迟清单见 §6 末）。

### A 组 · 行动结果（正常，全 L0）

| id | 名称 | 判据 | 成本 |
|---|---|---|---|
| `clean_sweep` | 干净行动 | won 且 `hostage_killed==0` 且 `executed==0` 且 `evidence_taken==evidence_total>0` | L0 |
| `s_rank` | 教科书 | `rank=="S"` | L0 |
| `no_kill` | 不杀之战 | `kills==0` 且 `arrests>=enemy_total>0`（保留原徽章） | L0 |
| `ghost` | 幽灵 | won 且 `damage_taken==0` 且 `shots_fired==0`（比"无伤"更狠：一枪没开还全身而退） | L0 |
| `untouched` | 无伤通关 | `damage_taken==0`（保留） | L0 |
| `blitz` | 闪电战 | `time < par[mission][0] × 0.85`（**改掉写死的 150**，见 §2.1） | L0 |
| `iron_evidence` | 铁证如山 | 物证收齐（保留，唯一有断言的那枚） | L0 |
| `all_rescued` | 民不为敌 | 人质全救出（保留） | L0 |
| `solo_run` | 单枪匹马 | won 且 `GameState.with_buddy==false`（单人干完）—— **已落地**；原稿叫「甩手掌柜」，那个名字说的是"把活派给队友"，跟"不带队友"正好相反 | L0 |
| `daily_s` | 今日份 | `daily` 且 `rank=="S"` | L0 |

### B 组 · 枪法与弹药（正常）

| id | 名称 | 判据 | 成本 |
|---|---|---|---|
| `deadeye` | 神射手 | `accuracy>=0.55` 且 `shots_fired>=25`（保留） | L0 |
| `surgical` | 外科手术 | `accuracy>=0.80` 且 `shots_fired>=20` | L0 |
| `headhunter` | 爆头大师 | `headshots>=8`（保留） | L0 |
| `bpm` | 一枪一个 | 最长连续命中 `>=6`（`stats_shot_hit`/`stats_shot_fired` 的连击，需在 begin_run 记连击；不改任何现有逻辑） | L1 |
| `low_ammo` | 省弹药 | won 且 `shots_fired<=20`（别墅 12 人 20 发以内） | L0 |
| `full_mag` | 永远留一手 | 整局 `mags[0]==0` 的换弹次数 == 0（**不打出空匣就换弹**，v2.6 弹匣制的天然成就；读 `weapon.gd` 的 `mags`） | L1 |

### C 组 · 战术与门（有趣 + 正常混）

| id | 名称 | 判据 | 成本 |
|---|---|---|---|
| `door_kicker` | 三脚门 | 单局踹开锁门 ≥3 扇（`Door.unlock_how` 现成写"踹开（第 N 脚）"，`door.gd:382/406`，只差一个 static 计数） | L1 ★ |
| `breacher` | 破门专家 | 用霰弹破锁 ≥3 扇（`unlock_how` 的另一支） | L1 ★ |
| `gap_shot` | 缝里塞惊喜 | 从门缝投入闪光弹 ≥1 次（`Door.gap_slot()` 那条路径，`player.gd` 的 G 键分支） | L1 ★ |
| `pierce` | 隔山打牛 | 穿透门/薄墙后命中 ≥3 次（`weapon.gd:286` 的两段循环里 `_penetrates()` 已经判出来了，只是没人计数） | L1 ★ |
| `dark_hands` | 夜行者 | won 且全程没开过手电（`player.gd:138` 的 toggle 处加一个 static 标记） | L1 ★ |
| `spotlight` | 聚光灯下的你 | 开手电状态下被敌人进入交战的次数 ≥1（现成 `alert_share`，只是没带原因；要带原因得改 `enemy.gd` 的 `_enter_combat`，那正是商场图在改的文件） | L2 ⛔ |
| `day_walker` | 大白天办案 | 时段=白天 且 won（result 补 `variant` 后为 L0） | L0 |
| `rain_storm` | 雨夜收工 | 时段=雨夜 且 `rank in [S,A]` | L0 |
| `hard_mode` | 硬核清房 | 难度=硬核 且 won | L0 |
| `trucker` | 压哨拦车 | 商场图 won 且卡车倒计时 `<10s` 时仍在跑（读 `GetawayTruck.time_left`，只读） | L1 ★ |

### D 组 · 队友、嫌犯与意外（**有趣为主**）

| id | 名称 | 判据 | 成本 |
|---|---|---|---|
| `paramedic` | 救死扶伤 | 单局拉起倒地队友 ≥2 次（`Buddy.revives` 是现成 static，取增量即可） | L0 ★ |
| `bad_deal` | 上过当 | 被反水的嫌犯重新进入交战 ≥1 次且本人存活过关（`enemy.gd:1223 _rebel()` 加一个 `EventBus.enemy_rebelled`） | L1 ★ |
| `negotiator` | 断腿谈判术 | 靠打四肢逼降 ≥4 人（`is_less_lethal_hit` 那条入口 `enemy.gd:1160`，加一个 static 计数） | L1 ★ |
| `handcuffs` | 铐不停手 | 累计逮捕 100 人（生涯，`arrests` 已经在结算里） | L0 |
| `flash_victim` | 亮瞎我自己 | 自己的闪光弹把自己晃到 ≥1 次（`explosion` 信号**不带投掷者**，`throwable.gd:60`；新增 `throwable_detonated(kind,pos,thrower)`，`thrower` 在 `weapon_manager.gd:176 _throw()` 里赋值 —— 玩家侧独有，不必动敌人） | L1 ★ |
| `one_boom` | 一锅端 | 单发破片雷同时命中 ≥2 名敌人（`throwable.gd:79` 那个循环里数一下；`throwable.gd` 只有 88 行且无人在改） | L1 ★ |
| `mate_down` | 别再跟我开火 | 队友被敌人击倒 ≥3 次的同一局仍过关（`Buddy.down_events` 增量） | L0 ★ |
| `close_quarters` | 贴脸有理 | 霰弹/近战在 <2m 击杀 ≥3（距离好问，**武器归属要 L2**，本轮推迟） | L2 ⛔ |
| `melee_only` | 拳拳到肉（修正版） | 近战击杀 ≥1 且 `shots_fired==0`（**改掉 2.2 那条错判据**；近战击杀用 `player.gd:179` 之后当场问 `enemy.hp<=0`，见 §2.2 修法） | L1 ★ |

### E 组 · 生涯累计（跨局，`career["ach"]` 之外再存进度数）

| id | 名称 | 判据 | 成本 |
|---|---|---|---|
| `veteran_10` | 出动十次 | `career["runs"] >= 10`（runs 已经在记） | L0 |
| `veteran_50` | 老兵 | `career["runs"] >= 50` | L0 |
| `flawless_season` | 全胜赛季 | 连续 5 局 won（`career["wins"]` 不够，需要 streak 字段） | L0 |
| `trifecta` | 三图各拿 S | 每张图都拿过 S（**这条顺带把 README:1051 那条待决项解决了**：档案要不要按图分账 —— 成就侧需要分账） | L0 |
| `collector_half` | 收藏家 | 成就目录达成过半 | L0 |

### F 组 · 耻辱柱（**已定要做**，牌面黑底白字）

| id | 名称 | 判据 | 成本 |
|---|---|---|---|
| `tribunal` | 纪律委员会 | 单局处决已投降者 ≥3（`executed` 已经在记，且已让评级封顶 B） | L0 ★ |
| `collateral` | 附带损害 | 单局人质死亡 ≥1（现在这条直接判任务失败，牌是"你确实砸过"） | L0 ★ |
| `trigger_discipline` | 走火大王 | 命中率 <10% 且 `shots_fired>=40` 的局 | L0 ★ |

**口味取向（已定）**：A/B/C 组是骨架，D 组是乐子（这个项目最有意思的系统是门、反水、断腿逼降、闪光弹误伤，
成就应该奖励这些"系统耦合出来的意外"，而不是再加一层数值门槛）。F 组耻辱柱**要做**，
牌面**黑底白字**，与正常牌一眼分得开。

---

## 5. 奖励取向（已定：纯荣誉 + 主菜单称号）

**只发荣誉，不发数值、不发装备、不动分数线。** 理由：装备解锁已经是两条设计好的门槛
（抑制器←搜干净屋子，三倍镜←漂亮收工，`game_state.gd:96`），再让成就发装备会把这两条稀释掉；
分数线不漂移是这个项目明文的取舍。

称号落在**主菜单画廊**（`main_menu.gd`，此文件没有并行 agent 在改）：一行"成就 22/41 · 称号：xxx"，
点开拓扑图 —— 已达成亮牌、未达成灰牌并写出判据（沿用 `unlock_hint()` 的思路 `game_state.gd:369`），
黑牌黑底白字。

结算屏只报本局新达成；**不挂 HUD**（要碰 `hud.gd`，那是并行热点），HUD 称号单独留到最后一波。

---

## 6. 分期与并行冲突纪律

### 分期（L1 已获批，所以第 1、2 波一起做，第 3 波推迟）

- **第 1 波（零埋点 + 骨架）**：`scripts/core/achievements.gd` + autoload + 目录（A/B/E/F 组 + 迁移后的 8 枚原徽章）
  + 自建提示层 + 主菜单画廊 + result 补 4 字段（`mission`/`difficulty`/`variant`/`with_buddy`）+ 修 §2.1/2.2 两条错。
  改到的现有文件：`project.godot`、`game_manager.gd`（3 处，都在 `_finish`/`badges`）、`game_state.gd`（2 行）、`results.gd`（1 段）、`main_menu.gd`（新面板）。
- **第 2 波（L1 埋点，已授权）**：C 组 + D 组 —— `door.gd`（踹门/破锁计数，现成 `unlock_how` 只差 static 累加）、
  `throwable.gd`（投掷者 + 一雷多命中）、`player.gd`（手电标记、近战击杀）、`enemy.gd`（反水信号、断腿逼降计数）。
  这一波里只有 `enemy.gd` 在并行热点上（1723 行、商场图刚加了 27 行）→ **它的两处埋点排在最后做**，
  先做 `door.gd`/`throwable.gd`/`player.gd`（`player.gd` 也热，但只加 2 行 static，可接受）。
- **第 3 波（L2 归属，本轮不做）**：武器击杀归属、贴脸距离、按原因归类的交战。等商场图合并进来之后再动
  `weapon.gd`/`enemy.gd` 的伤害签名。
- **第 4 波**：HUD 称号栏（要碰 `hud.gd`）。

### 推迟清单（本轮不交付，共 2 条）

| id | 名称 | 卡在哪 |
|---|---|---|
| `spotlight` | 聚光灯下的你 | 交战要带"因为手电"的原因 → 改 `enemy.gd:_enter_combat` |
| `close_quarters` | 贴脸有理 | 击杀要带武器归属 → 改 `weapon.gd`/`enemy.gd` 伤害签名 |

### 冲突纪律（多 agent 同仓库，已有约定）

1. **只用精确路径提交**，禁 `git add -A`；`_scratch/`、`*.log` 不碰。
2. 动共享文件前先 `git diff <file>` 读一遍在途改动，把追加位置让开（`event_bus.gd` 现在是尾部被商场图占了，我的块加在它后面并单独起一段注释）。
3. `verify.gd` 已被并行 agent 加了 530 行 —— **第 1 波不碰它**，成就判据用独立探针 `tests/probe_achievements.gd` 跑
   （项目已有 `probe_travel.gd`/`compile_probe.gd` 这类一次性场景式探针的先例）。第 2 波再往 `verify.gd` 折叠 4~6 条集成断言。
4. 成就目录不进 `Missions`/`UNLOCKS`/`DIFF_PLAN` 任何一张表，避免和"内容量"那条线抢同一份数据。

### 回归计划（第 1、2 波要交的证据）

- **判据纯函数**：喂 12 组构造的 result 字典，逐条问"该给哪几块牌"，每组配一条反证（差一点就不该给）。
  这一条顺带补上 §2.3 的账：**43 条里每一条都要有一条断言**，不再出现"7/8 徽章从未被证明拿得到"。
- **可达性抽查**：至少对最难的 3 条（`no_kill` 全 12 人戴铐、`ghost` 零开火过关、`melee_only` 纯近战）
  用一次性探针在真关卡里验一次"理论上做得到"，别把成就写成死牌。
- **迁移**：`career["badges"]` 里已有的旧中文名不丢收藏（映射后计数一致）。
- **存档**：达成后 `user://settings.cfg` 里真读得到（沿用 `_check_career()` 那条写法 `verify.gd:4852`）。
- **不回归破坏**：`rank()` 的分数线、`UNLOCKS` 两条门槛、`DIFF_PLAN` 标准档逐字等于原表、
  三张图各自的 `par` —— 这几条已有断言，改完必须仍全绿。
  **基线以开工当天实跑为准**：已提交的 V5.1 是 488 项，工作区里还有关节树（自述 497 项）与商场图两张新判据在途，
  动 `game_manager.gd`/`results.gd` 之前先跑一遍拿到当天的数，别拿文档里的旧数当基线。
- **提示层**：结算屏出现新成就文本，且 headless 不报错（`CanvasLayer` 在 dummy 渲染器下照样能建）。

---

## 7. 已拍板（制作人 2026-10-09）

| 问题 | 决定 | 对方案的影响 |
|---|---|---|
| 徽章与成就的关系 | **并进成就目录** | `badges()` 的内容迁成带 id 的 8 条，函数改为一行委托；`career["badges"]` 的旧计数迁移、不丢收藏 |
| 埋点许可 | **做到 L1**（加计数/信号） | 第 1、2 波一起做，C/D 组那些"有趣"的全在范围内；依赖 L2 的 2 条推迟（见 §6 推迟清单） |
| 耻辱柱 | **要，牌面黑底白字** | F 组 3 条进目录，画廊里黑底与正常牌一眼分开 |
| 奖励 | **纯荣誉 + 主菜单称号** | 不进 `rank()` 分数线、不进 `UNLOCKS` 门槛；画廊落在 `main_menu.gd`，HUD 称号留到第 4 波 |

**仍然只差窗口判**：目录里标 ★ 的 **16 条** —— 门四连（三脚门／破门专家／缝里塞惊喜／隔山打牛）+ 夜行者 + 压哨拦车 +
队友三连（救死扶伤／别再跟我开火／断腿谈判术）+ 上过当 + 亮瞎我自己 + 一锅端 + 拳拳到肉 + 耻辱柱 3 条。
这些判据写得出来、也测得到"拿不拿得到"，但"**这算不算有意思**"只有他在窗口里跑一遍才算数。
这与项目里所有手感项的处置方式一致。

---

## 8. 第 1 波已落地（2026-10-09 · 实测）

### 代码落点

| 文件 | 内容 |
|---|---|
| `scripts/core/achievements.gd` | **新增**。目录 29 条 + `evaluate()`/`project()` 纯函数 + 生涯档案 + 自建提示层（`layer=25`） |
| `tests/probe_achievements.gd` + `.tscn` | **新增**。判据探针（纯函数账 + 真关卡可达性账），不进 `verify.gd` |
| `project.godot` | +1 行 autoload |
| `core/game_manager.gd` | 结算补 5 个字段（`mission`/`difficulty`/`variant`/`with_buddy`/`enemy_total`）；`badges()` 整段删除，判据搬走 |
| `core/game_state.gd` | `career["ach"]` + `ach_of`；`career_text()` 的「徽章 N 种」改成「成就 x/y」 |
| `ui/results.gd` | 黑牌单独一行（只在砸局时显）+「★ 新成就 ◆…」一行 |
| `ui/main_menu.gd` | 新增「战 功 与 称 号」面板（ScrollContainer + RichTextLabel，金牌/灰牌/黑牌三种字色）；按钮从 6 个变 7 个，间距改 54px |

### 实测数字（都是当天跑出来的，不是自述）

- 成就探针：**132 项断言，失败 0**，`SCRIPT ERROR` 0 条。
  覆盖 = 目录自洽 6 + 单局类判据正向/反证 46 + 生涯类 15 + 闪电战按图推 4 + 展示口径 8 + 只读性 2 + 生涯投影 9 + 旧徽章迁移 11 + 不越界 2 + 真关卡可达性 20 + 环境哨兵等。
- 整轮回归（`tests/verify.tscn`）：**551 项**，改前基线 7 条失败 → 改后 5 条，**5 条全与成就无关**：
  厨房→车库动线超时、贴脸射击命中、门口 28° 缝的遮挡剔除 2 条、AI 最近间距 0.31m。
  成就相关的那两条仍然是绿的：`徽章列表已生成`、`收齐物证该给「铁证如山」（徽章：["闪电战","铁证如山","省弹药"]）`。
- §2.3 那笔账结清了：**29 条里每一条都有判据断言**（改前是 8 枚里 1 枚）。
- §2.1 修好并有边界断言：别墅 S 线 170×0.882=149.9s（他验过的那 150 秒），商场 80×0.882=70.6s ——
  探针里"商场 100 秒通关拿不到闪电战"这条红的就是改前那个方向反了的行为。

### 实机可达性（真关卡，不喂数字）

探针在别墅里把 12 名嫌犯全部 `state=SURRENDER` → `arrest()`，零开火打完，真人结算里真的亮了：
**不杀之战 / 幽灵 / 单枪匹马 / 无伤通关 / 闪电战 / 省弹药**，并当场验到结算字典里那 5 个新字段流到了结算屏、
`career["ach"]` 与 `user://settings.cfg` 都落了盘。

**没证明的**：「一枪未开」的可达性（判据要 `kills>0`，全铐走的局 `kills==0`，探针里显式断言它**不该**亮）。
它继承的是旧徽章那条从没被证明过的账，要等第 2 波的近战/破片击杀计数才能验 —— 别在文档里把它写成已验。

### 顺带量到两件与成就无关、但值得记的事

1. **回归每跑一局就把制作人的生涯档案 +1**：`verify.gd` 备份并还原了 `records`（排行榜）与装备选择，
   但**没备份 `career`**。他本地存档现在是「出动 774 次　全胜 472 次」，那是这些天各条线的测试刷出来的，不是他打的。
   成就落地后同一件事会多写一份 `career["ach"]`。修法是在 `_finish()` 的还原里补两行 career 备份 —— 但那是 `verify.gd`（并行热点），要不要现在插这一刀由他定。
   （我的 `probe_achievements.gd` 从第一次跑起就自己做了 career 备份/还原，没参与污染。）
2. **探针带了一个环境哨兵**：可达性那段先断言"这一局真绑着 2 名人质"。写它是因为跑第一遍时
   `hostage.gd` 正被并行改动打断（`_nav` 解析不到 → `spawn_hostages` 失败 → 屋里 0 人质），
   于是 `rank()` 里 `hostage_total == 0` 把「人质全救出」短路成满足，S 级白送 —— 那一刻「教科书」这张牌是假的。
   人质脚本修好后这条自己变绿了。**这类"依赖环境成立"的断言不写哨兵就会长期假绿。**

### 待他窗口判（第 1 波新增的这几处，headless 证明不了好不好看）

- 主菜单 7 个按钮 54px 间距会不会显得挤；「战功与称号」面板 700×566 落在屏幕右侧会不会压住标题。
- 画廊一屏 429px 高、29 条带分组头 ≈ 34 行 → 需要滚动；滚动条在 RichTextLabel + `fit_content` 下读不读得出来。
- 金牌(#d8c07a)/灰牌(#767d8b)/黑牌(#e9edf2) 三色是否一眼分得开 —— 「黑底白字」目前是**文本级**近似，
  真要黑底得换成一块 ColorRect 牌面（第 2 波或第 4 波做，取决于他判不判得出来）。
- 结算屏统计多了两行（黑牌 + ★ 新成就），`_stats` 那个 Label 高度写死 240，会不会把底下的排行榜文字顶出屏幕。
- 右上角成就弹条（716,84 起 548×40）压不压得到 HUD 的计时与弹药读数。
