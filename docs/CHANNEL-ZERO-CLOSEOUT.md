# 零号频道 · 里程碑结账总卷（M0–M5）

> 2026-11-15 物理归并，**内容零丢失**：各文档原文逐字保留，按主题分章。按里程碑分章，数字/裁决/回退全留；M4 的全阶段留账去向表置末。CHANNEL-ZERO-DESIGN.md（规划规格）保留独立。
> 原文件名以章节标题标注，旧引用对应本卷同名章节锚点。

## 目录

- [CHANNEL-ZERO-M0](#channel-zero-m0)
- [CHANNEL-ZERO-M1](#channel-zero-m1)
- [CHANNEL-ZERO-M2](#channel-zero-m2)
- [CHANNEL-ZERO-M25](#channel-zero-m25)
- [CHANNEL-ZERO-M3](#channel-zero-m3)
- [CHANNEL-ZERO-M4](#channel-zero-m4)
- [CHANNEL-ZERO-M5](#channel-zero-m5)

---

<a id="channel-zero-m0"></a>

## CHANNEL-ZERO-M0（原 docs\CHANNEL-ZERO-M0.md）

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


---

<a id="channel-zero-m1"></a>

## CHANNEL-ZERO-M1（原 docs\CHANNEL-ZERO-M1.md）

# 《零号频道》M1 主播 · 结账（2026-11-05）

设计：`docs/CHANNEL-ZERO-DESIGN.md` 第 3.1/3.2 节；契约：`M1_CONTRACT.md`。
施工在 worktree / 分支 `feat/channel-zero-m0`（基点 M0 结账 `feef6d8b`）。

**父级裁决（速度）**：派工单的 walk_speed 2.6 系父级笔误，与设计 3.2 的规则
（步行 3.6 < 主播 < 冲刺 5.6）冲突；施工方按规则取 4.6 正确，父级确认采纳 4.6 为定案，
不改回。慢压迫型变体将来若要，只动数据表一个数值。

**父级复验**：集成方独立复跑 `run_regression.py`（默认六件套 + horror_smoke + stalker_smoke，
输出 /tmp/cz_regress_m1）：8 套全绿——compile 145 / ui 37 / foundation 116 / mission_launch 57 /
classroom 11 / tv_station 11 / horror 21 / **stalker 13**，引擎错误全 0。SPECS 注册由集成方落笔
（stalker_smoke，全量集）。

## 交付

| 件 | 落点 |
|---|---|
| 主播状态机 | `scripts/horror/horror_stalker.gd`（`HorrorStalker extends Node3D`）：DORMANT→HERALDED→HUNTING→FROZEN→DISPERSED→COOLDOWN→DORMANT，无额外分支状态；tick(dt) 注入时间 |
| 主播数据 | `data/horror/channel_zero.json` 追加 `stalker` 段（只追加、既有键零改）：freeze_gaze_sec 6.0、hits_to_disperse 3、gaze_cone_deg 35、gaze_max_dist 18、gaze_decay_rate 1.5、spawn_min_dist 10.0、disperse_sec 0.6、spawn_rule farthest_screen_room_on_floor；冷却不重复存，运行时读 meta.stalker_cooldown_sec（75/45/25） |
| mode 接线 | `scripts/horror/horror_mode.gd` 扩充：实例化主播并注入 ctx（导航 SiteLevel.nav_path、房间/中心/楼层、gaze 判定、screens/progression）；导演 figure=="anchor" 预告由主播 adopt_herald 认领（不重复提交），figure=="player_self" 不生成实体；主播自身 start_herald 的预告带 stalker 标记不重复认领；_physics_process 推进 director.advance + stalker.tick，到期回调 on_herald_due；暴露 var stalker 与 debug_force_herald(room) |
| 测试 | `tests/horror/stalker_smoke.gd/.tscn`（新套件，未注册 SPECS——注册信息见文末，待集成方落笔）：完成标记 `[STALKER-COMPLETE] checks=N failures=F` |

## 关键口径与裁决记录

- **速度**：玩家实测常量（scripts/player/player.gd）步行 WALK_SPEED=3.6、冲刺 SPRINT_SPEED=5.6。
  派工单给的 walk_speed 2.6 低于步行值，与设计 3.2「步行 < 主播 < 冲刺」及检查①自相矛盾，
  本轮按设计规则取中值 **4.6** 落数据，待父级/用户裁决是否改回。
- **凝滞判定**：锥角/距离/手电的合成在 mode 的 `_stalker_gaze()`：手电读 **Player 自带真手电**
  `player.flashlight_on`（player.gd 既有 SpotLight3D + 开关），比派工单预想的 mode 占位 flag 更真；
  mode.flashlight_on 每帧同步该值、仅作无玩家时回落。状态机只消费 ctx.gaze()->bool。
- **照射计时衰减**：gaze 中断回 HUNTING，gaze_time 在巡猎中按 gaze_decay_rate=1.5/s 衰减不清零，
  再次对视接着累计（测试有专测：1.5s 累计 → 断视 0.6s → 余 0.75s）。
- **到期自验**：on_herald_due 会先查 screens 队列——本目标房预告仍在 pending 就拒绝生成。
  生成时机只认 screens 时钟，调用方提前回调也抢跑不了（测试有 6.9s 提前回调的反证）。
- **出生点**：玩家楼层屏幕房中距玩家最远且 ≥10m 者；无合格房保持 HERALDED 挂起、0.5s 重试，
  不降格贴脸生成。实测：玩家在街道入口时出生于 meeting1（会议室），距玩家 24.3m。
- **移动路线**：未复用 Enemy 类——它自带战斗 AI/感知/GameState 耦合，与主播「不攻击、只巡猎」
  的定位冲突且会把主线敌人语义带进本模式。改走契约允许的替代路线：ctx 注入
  SiteLevel.nav_path（NavigationServer3D.map_get_path）逐路点运动学推进，结账在此写明。
- **视觉路线**：程序化占位（契约的回落路线）：深色西装盒体人形 1.9m（腿/躯干/双臂/头）
  + 面部 QuadMesh 挂固定种子程序生成的静电噪点 ImageTexture（自发光）。未复用 NPC rig：
  gameplay_rig 的动画推进与主播运动学移动不匹配，M1 验收看行为闭环，造型 M2 做精。
  消散表现同为占位：DISPERSED 的 0.6s 内形体明灭，无粒子/散射。
- **无枪开局结论**：Player/WeaponManager **没有** unarmed/add API（setup 按 GameState 配装
  三槽+刀一次成型）。在只许动 horror_mode 的边界内做到：全槽视图模型隐藏 + 每槽
  ammo_in_mag=0、mags 清空，_physics_process 在 unarmed 期间逐帧保持隐藏（压住切枪重显）。
  测试断言全槽 invisible 且弹药为 0。残留与替代见留账。

## 验证（沙箱 Godot 4.7.2，自跑）

- stalker_smoke 直跑：**[STALKER-COMPLETE] checks=13 failures=0**，引擎错误 0。
  13 项构成：数据/速度带、预告不生成+pending、到期自验+HERALDED→HUNTING、出生房最远+≥10m、
  gaze+手电凝滞不移动、照射衰减不清零、持续照射消散→冷却、手电关不凝滞（反证）、
  受击 3 次消散、冷却 45s 到期回 DORMANT、楼梯间禁区 despawn、完整闭环连跑 10 次、
  mode 场景组（无枪开局断言 + debug_force_herald 经真实 7 秒预告在真导航图上生成，
  出生 meeting1、距玩家 24.3m、等待 421 物理帧）。
- M0 horror_smoke 回归直跑：**[CHANNELZERO-COMPLETE] checks=21 failures=0**（mode 扩充未破 M0）。
- 默认六件套 + horror_smoke（run_regression.py）：**PASS** —— compile 145/0、ui 37/0、
  foundation 116/0、mission_launch 57/0、classroom_smoke 11/0、tv_station_smoke 11/0、
  horror_smoke 21/0，引擎错误全 0（输出 /tmp/regress_m1）。

## 留账

1. ~~walk_speed 2.6 vs 4.6 待裁决~~ 已裁决：4.6 定案（见文首）。
2. **P17 真实授予未做**：mode.pickup("p17") 目前只置 has_pistol + 导演 flag 落账；
   WeaponManager 无 add API，造 API 要动主线文件，超出 M1 边界。M2 接真交互时与主线协调
   （候选：WeaponManager 加 add_weapon(data) 或 horror 专用配装入口）。
3. **刀槽近战残留**：无枪期间玩家切到刀槽仍可能触发 knife 逻辑（视图已隐藏、逐帧压制），
   彻底禁用需主线给状态位，同上 M2 一并处理。
4. **register_hit 实际命中接线未做**：状态机接口已就绪且被测试驱动；玩家武器命中主播的
   转接依赖留账 2 的真 P17，M2 随切片接（主播无碰撞体——M1 为 Node3D 运动学，
   接命中时需加受击体/区域，与造型做精同批）。
5. **主播接触玩家无任何后果**：设计未给 M1 阶段的抓获/伤害规则，巡猎到玩家位置即贴身
   徘徊（靠凝滞/消散规则周旋）。规则待 M2 切片设计时定（建议与演播厅章的消散教学一并定）。
6. **英雄屏仍为数据预告**：屏幕上还看不到主播影像，真第二相机/预告卡表现 M2 评估（契约口径）。
7. 同房双预告的到期自验以「同房 pending 存在」判抢跑：同房两条预告若一前一后到期，
   第一条到期时第二条仍 pending 会压住生成，直到第二条也到期——1F 事件表里同房预告
   不同帧提交，实际影响为生成略晚，不丢遭遇；M2 若做同房连续预告需改按条目核对。
8. **gaze 无遮挡判定（父级捕获发现）**：凝滞判定只有锥角+距离+手电，没有视线遮挡射线——
   捕获中主播隔着建筑外墙、在玩家视野外即被凝滞并消散。真实玩法里这会让玩家
   「没看见它就把它瞪没了」，破坏「必须看着它」的核心规则。M2 必须加遮挡射线并补反证测试
   （隔墙同向不冻结 / 开门后同条件冻结），已写进 M2 契约第 5 项。
9. **出生点为房间几何中心**：实测出生会议室中心与会议桌占位重合（捕获画面可见桌沿与
   人形盒体重叠带）。M2 改为导航路径首点落位并加「出生点在导航网格上」断言（契约第 6 项）。
10. 捕获特写构图两次未拍到完整人形（占位盒体过近即成黑块）：行为证据以日志状态链
    （herald→meeting1 生成→凝滞→受击×3→DISPERSED→COOLDOWN）与套件为准；
    造型多角度审图在 M2 造型做精时按正式标准交付，M1 不以特写冒充。

## 回退

新增 `scripts/horror/horror_stalker.gd(.uid)`、`tests/horror/stalker_smoke.gd(.uid)/.tscn`、
本文件；修改只有 `data/horror/channel_zero.json`（追加 stalker 段）与
`scripts/horror/horror_mode.gd`（M1 接线段）。
删新增文件、还原两处修改即完全回退；主线文件零改动。

## 套件注册信息（给集成方）

- 套件名建议：`stalker_smoke`
- 文件：`tests/horror/stalker_smoke.tscn`（SPECS 路径按 run_regression 惯例写 `horror/stalker_smoke.tscn`）
- 完成标记正则：`\[STALKER-COMPLETE\] checks=(\d+) failures=(\d+)`
- 最少检查数：13；建议超时：180s（实测单跑约 18s，含建图）
- 默认六件套不加（与 horror_smoke 同口径，全量集注册）


---

<a id="channel-zero-m2"></a>

## CHANNEL-ZERO-M2（原 docs\CHANNEL-ZERO-M2.md）

# 《零号频道》M2 Vertical Slice（2F 做精）· 结账（2026-11-05）

设计：`docs/CHANNEL-ZERO-DESIGN.md` 第 4 节第二章 / 3.5 节；契约：`M2_CONTRACT.md`；
任务口径以父级派工单为准（与契约冲突处从派工单）。施工在 worktree / 分支
`feat/channel-zero-m0`（基点 M1 结账 `64f5f469`）。**未提交**（集成方统一提交）。

## 交付（按派工单 9 项）

| # | 项 | 落点与口径 |
|---|---|---|
| 1 | ch2 事件落表 | `data/horror/channel_zero.json`：ch2 scope outline→**m2**；新增 **12 条** ch2 事件（总事件 13→**25**，≤40 预算）；power_f2_main scope outline→m2。动线 corridor2→newsroom→voice_booth→equipment→control_room→studio→greenscreen→edit→office2 全覆盖：REC 教学（enter corridor2，屏幕规则 2）、编辑部氛围+tape_newsroom、录音棚求救声（sound 占位 id `player_sos_future`）+预告、设备间复电（critical）、导播间 tape_hdd（pickup，critical）、演播厅直播（enter studio：提词器三段 subtitle + spawn_shadow `guest_chair` 变体 + lighting broadcast，critical）、tape_mother（pickup，critical，附 blackout 转场）、绿幕合成一吓、剪辑室时间线氛围、制片办公室氛围、stairwell2 收章（requires power_f2+tape_hdd → chapter_complete ch2）。门禁补：`gate_stair_f3`（stair，需 power_f2_main+tape_hdd）、`gate_control`（d_control，需 power_f2_main）。**吓点配比自查**（事件 `scare` 字段为账）：环境 3（newsroom/edit/office2）/ 预告 3（REC/tape_newsroom/绿幕）/ 遭遇 2（录音棚/演播厅直播），与设计配比逐项相等；其余 4 条为进程/剧情（scare=none）。剪辑室按「氛围事件」落（时间线字幕），未新增磁带——7 盘磁带账（主线 3）是 horror_smoke 钉死的账，不为一句「剪辑室 tape」破账 |
| 2 | 灯光三态做精 | `horror_mode.apply_lighting_state` 升级为分组：全楼系数（normal 1.0 / blackout 0.05 / broadcast 0.4）× 楼层组（broadcast 时 f2=0.55）× 演播厅（broadcast 时 0.85 且点光转红 (1.0,0.22,0.16) = ON AIR 语义，恢复态逐灯还原初始色/能量）；**灯板自发光入状态表**（销 M0 留账 1）：灯具摆件四类（ceiling_panel_light/studio_light_hanging/caged_lamp/softbox_light，与 Builder.LIGHT_FIXTURES 同表）网格在 blackout 时盖无自发光暗材质（熄灭），恢复时清 override；屏幕类摆件不在灯具表、blackout 下继续自发光——「只剩屏幕光」是构造结果不是调参。测试：horror_smoke 场组断言灯板开关跟随 blackout、演播厅 broadcast 红色+能量、切回 normal 颜色还原；三态往返由同一组断言覆盖 |
| 3 | 主线协调（P17 真授予） | **只给方案 + horror 侧适配层已就位，主线文件本轮未动**。方案全文见下节。horror 侧：`mode.grant_weapon(id)` 改走可替换 `weapon_grant_handler` Callable，默认占位实现（has_pistol/has_shotgun + 分章弹药计数入 horror 账）；批准后外部注入真 Callable 即可，事件表/导演/pickup 链零改 |
| 4 | 抓获规则 | stalker：`catch_dist=1.2 / catch_sec=1.0` 入数据 `stalker` 段；HUNTING/FROZEN 共用 `_update_catch`——贴身累计满 1.0s 触发（caught_count+1、回 DORMANT、ctx.caught 回调），脱离按 1:1 衰减不清零。mode 侧 `apply_caught()`：全屏静电占位（HorrorUI 的 ColorRect，alpha 0.95 起 1.2/s 衰减）+ 玩家送回存档点 + 资源回滚（progression.restore 到快照 achieved、弹药/武器持有回快照值）+ 主播回 DORMANT。存档点最小口径：出生街道为初始快照，进新楼梯间自动刷新（楼梯间=禁区=安全点，与设计 3.5「楼梯间存档」一致；章中第二存档点未做，留账）。`HorrorProgression.restore()` 为本项新增的进程回滚 API。测试：stalker_smoke 抓获组（0.9s 不触发+脱离衰减归零 反证 / 满 1.0s 触发）+ mode 集成组（改账后 apply_caught 位置/进程/弹药全回快照） |
| 5 | gaze 遮挡 | `mode._stalker_gaze` 末段加视线射线：`gaze_line_blocked(from,to)` 用 PhysicsRayQueryParameters3D、mask=**1**（site 静态几何层 LAYER_STATIC；玩家层 2、主播无碰撞体，不自挡；关着的门挡视线为正确行为）。stalker_smoke 反证组（真实场景）：走廊点 (11,1.6,13.75)→会议室 (15.5,1.6,8.75) 射线穿墙=blocked=true；会议室同室两点=blocked=false |
| 6 | 出生贴网格 | stalker `_try_spawn` 落位改 `_nav_spawn_position`：沿「出生房中心→玩家」nav_path 走 **1.2m** 落位（路径点天然在网格上），无路径退回中心+nav_snap 吸附；mode 经 ctx 注入 `nav_snap`（map_get_closest_point）实测落位到最近导航点距离存 `spawn_nav_dist`。测试断言（真实场景）：spawn_nav_dist<0.5 且落位距出生房中心 >1.0m。**口径**：会议桌 AABB 未直接用——桌在会议室中心带（table_meeting 摆件位于房间中心附近），以「距房间中心 1m 半径禁区」近似并在此写明；落位实测值见验证节 |
| 7 | 真交互第一批 | `data.interactables`（12 点：签到表/两层配电箱/P17/M870/7 盘磁带，id·kind·room·世界坐标·中文标签全数据化，坐标源：level 锚点与房间 bounds 中心）；mode：相机前向锥判定 `interactable_aimed(from, forward)`（≤2.2m、≤25°、最近点、已消费点不再命中）→ HorrorUI 提示 Label（屏幕下方居中「[F] 互动/拿取 · 名称」）→ interact 键（主线既有 `interact` 动作，Player 同名占用为门/家具交互，两路并行不冲突）→ activate 走 mode.interact/pickup 并消费该点。测试：aimed API 正对命中/背对未命中/超距未命中三向 + 场景组真提示（玩家站到签到表前，prompt_visible 且文案含「签到」） |
| 8 | 英雄屏表现第一版 | 按派工单回落路线：定位到**真实摆件**（演播厅 `led_wall_curved` / 导播间 `monitor_wall`，经 props_builder.by_id），朝房间中心 0.9m 处放程序化屏面（QuadMesh 2.2×1.1 + Label3D），`update_hero_cards()` 每帧同步：本层有 pending 预告→「预告卡」态（红橙自发光 + 「预告 ▶ 目标房名」），否则待机（蓝调 + 「零号频道」）。测试断言 pending 出现后两块 2F 卡状态切 herald。**真第二相机结论（只记录）**：本版不做——一张 256p 副相机在沙箱软渲染下无法测出可信的帧成本，实机（验收点 D）前不押注；状态卡已承载「目标房预告」的全部玩法信息，第二相机纯属表现升级，留 M3/M4 议 |
| 9 | 主菜单入口 | 主线文件改动（仓库明文允许的「新增按钮」范围）：`scripts/ui/main_menu.gd` 加 `channel_zero_requested` 信号 + 中列新增按钮「零号频道 · 深夜电视台」（走既有 `_btn` 工厂，同宽同中心）；第五颗按钮使中列总高溢出，整列在同文件内收紧（按钮高 46→40、间隔 9→7、间隔块 12→6）+ 版本号 y524→560，ui 审计终过（过程见验证节）；`scripts/main.gd` 加一条信号连接 → LoadingGate.transition 到 horror 场景（与训练/回放库同款接法）。默认入口、存档、出击配置零改。返回路径：horror 场景 `_unhandled_input` 监听 ui_cancel（Esc）→ `return_to_menu()` 切回 main.tscn（冷启 auto_start=false 落主菜单，与主线「回主菜单」同路）。compile/ui 套件结果见验证节 |

## 主线协调方案（第 3 项，待父级批准后另行施工）

**现状实查**（`scripts/weapons/weapon_manager.gd`）：`WeaponManager.setup(p, cam)` 在 Player
构造时一次性按 `GameState.gun_id(slot)` 建三槽 + 刀（weapons[3]），**没有** add/grant API；
horror 的无枪开局只能靠「视图隐藏 + 弹药清零 + 逐帧压制」（M1 留账 2/3）。已有先例：
`add_throwables(kind, n)` 是同文件里的「补给入口」——补给类增量 API 是这个文件接受过的形态。

**拟改（只动 1 个主线文件 + horror 侧 1 处注入）**：
1. `scripts/weapons/weapon_manager.gd` 新增两入口（照 add_throwables 的先例风格）：
   - `grant_weapon(id: String, mags: Array) -> int`：`WeaponData.make(id)` → apply_loadout
     （默认附件：无消音/红点/战术手电关）→ `Weapon.new()` + `vm.holder.add_child` +
     `w.setup(_player, _cam, d, vm)` → 放入指定语义：手枪类替换「空手枪槽」语义需要先有
     第 2 点的槽位状态位；返回 weapons 下标，失败（id 不在枪表）返回 -1 不改现状。
   - `set_slot_enabled(slot_kind: String, on: bool) -> void`：槽位启用位（pistol/rifle/
     shotgun/knife 四类各一）；`_switch_to`/`_unhandled_input` 切到禁用槽直接拒绝，
     `is_knife_equipped()` 在 knife 禁用时恒 false（顺带堵死 player.gd:183 的
     knife_attack 调用点，**player.gd 不用改**）。
2. horror 侧：mode 在 Player 构造后调 `set_slot_enabled` 全关（替代逐帧压制），
   pickup p17 时把 `weapon_grant_handler` 的真实现注入：grant_weapon("p17", [12 发×1 匣])
   并启用 pistol 槽；m870 同理（shotgun 槽，4 发）。无枪开局的 `_hide_weapons` 压制随之删除。
**影响面**：WeaponManager 是全武器共用件——grant 只在「局内新增 Weapon 节点」一条新路，
setup 既有路径逐字不动；槽位启用位默认全开，主线对局行为不变（需一条断言钉住：
默认全开时 _switch_to 行为与现版一致）。存档格式不动（授予只活在本局 WeaponManager 内）。
**主线回归（批准施工时必跑）**：默认六件套 + `unified_arsenal`、`fps_state`、`fps_reload`
（Weapon 构造/弹药账邻接面）+ horror/stalker 两套（注入后真授予断言替换现占位断言）。
**风险**：FpsDirector 只为步枪槽与 M870 建导演——P17 走旧路径（Weapon 自带视图），
grant 一把手枪不触发导演装配，这点已在 weapon_manager._attach_director 的判据里自洽；
若将来 grant 步枪类，需另议导演重装配，本方案不含。

## 验证（沙箱 Godot 4.7.2）

- horror_smoke（扩充）：**[CHANNELZERO-COMPLETE] checks=30 failures=0**（M0 的 21 + M2 新增 9：
  ch2 转正/配比、交互点合法、gate_stair_f3 双条件、ch2 导演链、灯板开关、演播厅红、
  英雄屏卡、交互 API 三向、真提示）。
- stalker_smoke（扩充）：**[STALKER-COMPLETE] checks=17 failures=0**（M1 的 13 + M2 新增 4：
  抓获计时正反证、出生贴网格、gaze 遮挡反证、抓获回滚集成）。
- 默认六件套 + 两套 horror（run_regression.py，输出 /tmp/cz_regress_m2）：compile 145 / ui 37 /
  foundation 116 / mission_launch 57 / classroom 11 / tv_station 11 / horror 30 / stalker 17，
  引擎错误全 0。**过程留痕**：首轮 ui 红 1——新按钮把「退出」文字块压到版本号（y524）上；
  修法在 main_menu.gd 内（_btn 高 46→40、中列间隔 9→7、间隔块 12→6、版本号 y524→560），
  ui 复跑 37/37、compile 复跑 145/145 均绿（/tmp/cz_regress_ui3、/tmp/cz_regress_compile2）。
- 关键实测值：主播出生落位 nav_dist=**0.0**（落点在导航网上）、距会议室中心 **1.2m**
  （恰为路径步进量，会议桌中心带已离开）；灯具网格共 **209** 个纳入状态表；
  演播厅 broadcast 点光实测能量 0.978（1.15×0.85）、颜色 (1.0,0.22,0.16)，回 normal 后
  颜色逐值还原 (1.0,0.94,0.84)；抓获回滚后 overlay alpha 0.95、弹药回快照值。
- 捕获（xvfb 软渲染，`tests/horror/chapter2_capture.gd`，产物 /tmp/cz_m2b/）：
  `d_studio_broadcast.png`（演播厅 broadcast：天花/地板染红、灯板亮、LED 墙蓝）、
  `e_studio_blackout.png`（同机位 blackout：灯板全黑、只剩 LED 墙与屏幕自发光）、
  `f_hero_card.png`（导播墙预告卡 herald 态：橙红卡面 + 「预告 ▶ 新闻演播厅」）。
  首拍发现 Label3D 字号过大溢出卡面，已修（pixel_size 0.008→0.0022）并重拍确认收进卡面。
  沙箱软渲染只作结构/状态证据，亮度终值仍挂实机验收点 D。

## 留账

1. **主播造型做精未做**：派工单 9 项未含契约第 3 项的造型部分（西装分层/静电面滚动/消散粒子），
   本轮主播仍为 M1 程序化占位；受击 register_hit 的真命中接线依赖第 3 项主线授予（P17 尚是
   占位），一并顺延——批准主线方案后与造型同批做。
2. 演播厅直播的「念/不念二选一」未做分支：现为提词器三段字幕 + 嘉宾椅 spawn_shadow
  （mode 侧目前只落日志，未生成椅上人影实体）——演出实体化留 M3 章节做精时一并。
3. 存档点只有楼梯间一类（章中第二存档点未落）；抓获静电为 ColorRect 纯色占位，无噪点纹理。
4. 录音棚求救声为 sound 事件占位 id，未接真实音频素材（主线语音管线合成留 M3 音频批）。
5. 英雄屏卡放在摆件前 0.9m 悬空（无支架建模），近距离看是浮空卡——M3 若做第二相机时
   改为直接替换摆件屏面材质。
6. ch2 完成门是导演事件链与数据账层面；「没看过设计的人玩通 2F 并复述规则」的验收门
   本质需真人，云端无法自证，挂实机验收点 D 一并验。

## 回退

horror 侧：还原 `data/horror/channel_zero.json`、`scripts/horror/`（mode/stalker/progression）、
`tests/horror/`（两套 smoke 扩充 + chapter2_capture 新增）即回 M1。
主线侧仅两处：`scripts/ui/main_menu.gd`（信号+按钮）、`scripts/main.gd`（一条连接），
各自单文件可回退；`docs/FEATURE-MAP.md` 与本文件为文档。

## 套件注册信息（给集成方）

无新增套件：检查全部扩进既有 horror_smoke（21→30）与 stalker_smoke（13→17），
SPECS 既有最少检查数（21/13）仍满足，**建议集成时把 SPECS 最少检查数同步抬到 30/17**。


---

<a id="channel-zero-m25"></a>

## CHANNEL-ZERO-M25（原 docs\CHANNEL-ZERO-M25.md）

# 《零号频道》M2.5「真武器批」· 结账（2026-11-05）

设计：`docs/CHANNEL-ZERO-DESIGN.md` 3.1/3.2 节；批准文本：`docs/CHANNEL-ZERO-M2.md`
「主线协调方案」节（父级已批准）。施工在 worktree / 分支 `feat/channel-zero-m0`
（基点 M2 结账 `6a74926a`）。**未提交**（集成方统一提交）。

主线改动面严守批准文本：只动 `scripts/weapons/weapon_manager.gd` 一个主线文件，
**player.gd 未动**（论证见第 2 项）。

## 交付（按派工单 4 项）

| # | 项 | 落点与口径 |
|---|---|---|
| 1 | WeaponManager 授予 API | `scripts/weapons/weapon_manager.gd` 新增：`grant_weapon(id, mags) -> int`（照 `add_throwables` 先例风格；`WeaponData.slot_of(id) < 0` 返回 −1 不改现状；**同 id 已在槽 → 原地重发不换节点**——M870Director 在 setup 时捕获 `weapons[slot]` 对象引用、FpsDirector 同理，换节点会让导演指着旧枪；异 id 才新 Weapon 顶替该槽、旧节点 queue_free，顶替步枪槽不重装配 FpsDirector（批准方案明示不在职责内）；附件走默认 loadout：`apply_loadout(d, false, OPTIC_DOT, false)`）；`_issue_ammo(w, mags)`（上膛一满匣 + mags 逐匣入备弹，每匣钳到 mag_size）。槽位启用位 `_slot_enabled = {pistol, rifle, shotgun, knife}` 默认全开 + `set_slot_enabled/slot_enabled/_kind_enabled`（按 `WeaponData.model_kind` 映射，smg/sawed/launcher 等未登记 kind 恒视为启用）。守卫落点：`_switch_to` 在导演 try_switch 之前拒绝禁用槽；`_try_shoot` 拒绝禁用类（FpsDirector 开火走 `wm._try_shoot()` 故被覆盖；M870Director 直调 `weapon.try_fire`，但禁用时切不过去、成不了 current，不可达）；`is_knife_equipped()` 在 knife 禁用时恒 false。**默认全开行为不变断言**：落 horror 侧 `stalker_smoke` 场景组㉗（全开后切枪恢复 + grant 非法 id 返回 −1 且 weapons 数不变），未改任何主线测试文件 |
| 2 | horror 侧真授予接线 | `scripts/horror/horror_mode.gd`：`_apply_unarmed_start` 改走 `set_slot_enabled` 四类全关 + 一次性隐藏/清弹，**删除 `_hide_weapons` 逐帧压制**及其 `_physics_process` 调用（M1 留账 2/3 的压制方案退役）。`grant_weapon(id)` 重写：先落 horror 账（p17 首次 +12、m870 首次 +4，与 M1/M2 同口径）→ `_sync_weapon_state()` → `_switch_to_weapon(id)`；`weapon_grant_handler` 接缝保留（注入时 handler 自理）。`pickup` 已支持 `pistol_ammo`/`shotgun_ammo` 键（amount≤0 时回落 12/4，与本体配给同额）经 `add_pistol_ammo(n)`/`add_shotgun_ammo(n)` 落账后同步真枪。**对齐口径（写死在代码注释）**：账上发数恒等于真枪 `ammo_in_mag + 全部备匣发数`；同步方向永远账 → 枪；`_sync_one_weapon` 把总数编码为「匣内优先装满、余数按满匣拆备匣」；未持有 → 禁用该槽 + 清空该枪弹药 + 正持着则收起视图。`apply_caught()` 回滚账后同步调用 `_sync_weapon_state()`（抓获回滚与真枪不再脱节） |
| 3 | 命中接线 | 管线选择与理由见下节。落法（对主线零侵入、主线伤害结算数值零改）：主播加受击 Area3D（`horror_stalker.gd::_build_hitbox`）+ mode 侧连接 `EventBus.shot_landed` 归因计数。测试：stalker_smoke ㉔（真开火命中计数 +1、背对反证不计数）+ ㉕（三发 DISPERSED） |
| 4 | 主播造型做精 | `horror_stalker.gd` 视觉节整体重写，M1 盒体占位退役。路线：复用主线 `HumanoidRig`（与嫌犯/人质同源）关节人形，不接 Enemy 战斗姿态；材质分层（外套深炭 / 胸口层浅半档 / 衬衫领口 + 暗红领带挂 Chest 关节 / 皮肤不自然灰白 / 黑发 / 皮鞋）；比例微错 `_rig.scale = (0.94, 1.07, 0.94)`（约 1.9m，纵拉横收）；专用垂臂姿（rig 自带 POSE_RELAXED 是持枪者放松姿、右小臂弯起 82.4° 像端着不存在的枪，不可用——`set_pose` 双臂垂落微僵：UpperArm ±7° z、LowerArm 7°）；静电脸：48×56 固定种子噪点贴图（每 5 行一条暗带 = 行扫描感）挂 Head 关节前方 QuadMesh，`_drive_visual` 每 tick 以 0.45/s 滚动 `uv1_offset.y`；动画驱动：`tick` 末尾 `_rig.update(dt, _anim_speed)`（按巡猎实测位移速度摆动，站立回待机）+ 造型根呼吸微浮（sin 1.5Hz × 6mm）。**消散演出升级**：`_flicker_visual` = 18Hz 明灭 + 横向撕裂（造型根正弦 x 位移/横向拉伸，进程越深越开）+ 脸部 emission 0.7→2.7 增亮；进 COOLDOWN 时 `_reset_visual_fx()` 还原。捕获 5 张见验证节 |

## 命中管线选择与理由（第 3 项）

**调研结论**：主线弹道 = `Weapon._fire_bullet` 自带射线（mask `1|4|Hitboxes.LAYER|128`、
`collide_with_areas=true`），命中 Area 按 meta `target` 认人，`apply_hit_on_person` 只结算
Enemy/Hostage。主播不是 Enemy/Hostage，走这条结算路要么改主线结算、要么把主播伪装成
Enemy（会牵连 AI/计分/导演），两条都越批准面。

**选定落法**（horror 侧适配，主线零侵入）：

- 主播加受击 Area3D：层 = `Hitboxes.LAYER`（32）、mask=0、Box 0.56×1.95×0.36 @ y0.98，
  meta `target` = 主播本体、`body_part=torso`。效果：弹丸停在体表（视觉/手感正确），
  主线 `apply_hit_on_person` 因 target 不是 Enemy/Hostage 不结算任何伤害数值。
- 归因计数走广播：mode 在 `_setup_stalker` 连接 `EventBus.shot_landed`（weapon.gd 注明
  只在玩家武器路径发），`_on_shot_landed` 把落点归因——状态为 HUNTING/FROZEN 且落点在
  主播身体圆柱内（以脚下为原点、半径 0.5、高 −0.1..2.05）→ `stalker.register_hit()`。
  霰弹逐丸广播逐丸计数，近距离一发多丸命中自然凑满 3 次消散（与设计「1 发 M870 近距离
  消散」同义，不另设霰弹特判——只定规则不为单场景加条件）。
- 受击体 `monitorable` 只在 HUNTING/FROZEN 开（`_try_spawn` 开、`_disperse`/`_to_dormant`
  关）：`visible=false` 关不掉物理，不显式关会隔空打中潜伏主播。

## player.gd 不改的验证结论（第 1 项）

批准方案的论证已实查成立：`player.gd:183` 的近战分流只认 `is_knife_equipped()` 入口，
knife 槽禁用时该入口恒 false，调用点被堵死，player.gd 无需任何改动。
**残留（如实记录）**：knife 禁用时玩家近战会落到枪托 jab 路径（视图已藏）——是「无刀」
而非「无近战」，伤害逻辑为枪托而非刀；horror 侧当前无依赖刀近战的设计点，留账 1 跟踪。

## 验证（沙箱 Godot 4.7.2）

- stalker_smoke（扩充 17 → **24**）：新增 M2.5 场景组 7 项——㉑ 无枪期四槽禁用/
  切枪拔刀全拒、㉒ p17 真授予（槽 2 真枪、切到手枪、账=枪=19 发）、㉓ 步枪槽仍禁用 +
  `add_pistol_ammo(15)` 后账枪同为 34、㉔ 真开火命中（计数 1）+ 背对反证不计数、
  ㉕ 三发 DISPERSED、㉖ m870 真授予（槽 1、账=枪=4 发）、㉗ 主线默认行为不变
  （全开后切枪恢复 + grant 非法 id −1 且 weapons 数不变）。
- horror_smoke 维持 **30** 项（无枪开局断言改走槽位禁用口径，等价覆盖原压制断言）。
- 全集（run_regression.py，输出 /tmp/cz_m25_full）：**PASS**——compile 145 / ui 37 /
  foundation 116 / mission_launch 57 / classroom 11 / tv_station 11 / unified_arsenal 89 /
  fps_state 218 / fps_reload 4172 / horror 30 / stalker 24，引擎错误全 0。
- 命中测试落点口径：街道射界被建筑立面挡枪（z≈22.07 有 Structure 碰撞体），测试改在
  corridor1 直道（玩家 (28.0, 0.05, 13.75)、主播锚点 (25.5, 0, 13.75)、玩家
  rotation.y=−PI/2 瞄锚点+(0,1.1,0)），朝向靠写 `_yaw/_pitch/_recoil_*` 私有量 + 等物理帧
  生效（测试内 `_aim_player_at` 助手）。
- 捕获（xvfb 软渲染，`tests/horror/stalker_visual_capture.gd`，env `CZ_CAPTURE_DIR`）：
  5 张存 `~/workspace/linear_horror_design/captures_m25/`——`a_front.png`（正面：西装
  分层/领带/静电脸/垂臂可读）、`b_side.png`、`c_back.png`、`d_face.png`（静电脸近景）、
  `e_disperse.png`。出生摆拍点为大堂空地锚点 (5,0,17.25)，靠玩家 gaze 冻住摆拍，
  脚下无穿桌椅。**`e_disperse.png` 是摆拍口径（如实写明）**：实时轮询在软渲染下抓不稳
  0.6s 窗口，最终关 mode 物理推进、把 state_timer 钉在 0.25（亮相位、撕裂进程过半）
  手动调 `_flicker_visual()` 后拍；静帧里撕裂幅度小、主要证据是脸部过曝增亮，动效本质
  是动态效果。所有捕获图右下角有本项目固有的 VM 枪械覆膜伪影（既往 M2 捕获同样存在，
  非本批问题；自由相机捕获须 `cull_mask &= ~(1 << 9)` 剔除视图模型层）。

## 留账

1. knife 禁用后玩家近战落枪托 jab 路径（见上「验证结论」残留）：视图已藏，非刀伤害
   逻辑；若 M3 需要「完全无近战」，需另议 player.gd 或 WeaponManager 近战入口。
2. 弹药拾取点位未落数据：当前 events/interactables 里没有任何弹药拾取点位，45 发
   （12/15/12/6 分章）只是数据层总账；`add_pistol_ammo`/`add_shotgun_ammo` API 已备，
   事件表将来落点时直调即可。
3. grant 异 id 顶替步枪槽不重装配 FpsDirector（批准方案明示范围外）：horror 只授予
   p17/m870 且默认配装下均为同 id 原地重发，不触发此路；将来 grant 步枪类须另议。
4. 英雄屏真第二相机仍未做（M2 留账 5 延续，留 M3/M4 议）。
5. 主播造型为 rig 方块风、与全作人物同源；脸部滚动与消散撕裂的真实观感挂实机
   验收点 D（沙箱软渲染只作结构证据）。
6. M2 既有留账未动：演播厅「念/不念」分支与嘉宾椅人影实体、录音棚音频素材、
   章中第二存档点、英雄屏卡悬空 0.9m。

## 回退

主线侧：`scripts/weapons/weapon_manager.gd` 单文件回退即回 M2 口径（grant/槽位启用位
为纯新增，主线既有路径逐字未动）。
horror 侧：还原 `scripts/horror/horror_mode.gd`、`scripts/horror/horror_stalker.gd`、
`tests/horror/stalker_smoke.gd` 并删除 `tests/horror/stalker_visual_capture.gd` 即回 M2。
`docs/FEATURE-MAP.md` 与本文件为文档。

## 套件注册信息（给集成方）

无新增套件：检查全部扩进既有 stalker_smoke（17→**24**），horror_smoke 维持 30。
**建议集成时把 SPECS 中 stalker_smoke 最少检查数同步抬到 24**，horror_smoke 维持 30。


---

<a id="channel-zero-m3"></a>

## CHANNEL-ZERO-M3（原 docs\CHANNEL-ZERO-M3.md）

# 《零号频道》M3 结账 · 全程贯通（ch3/ch4/终章 + 双结局 + 独立存档）

> 基点：M2.5 结账 `23efc2f5`。本结账对应工作区未提交改动（由集成方统一提交）。
> 契约：`~/workspace/linear_horror_design/M3_CONTRACT.md` + 工单（与契约冲突处以工单为准）。
> 事件总账到顶：25 → **40 条**（硬顶 40 已满）；interactables 12 → 23。

## 交付清单（按工单 7 项）

1. **ch3 落表 +8 条**（`data/horror/channel_zero.json`，scope=m3）：镜面事件（enter makeup：
   `mirror_figure` 动作——化妆间 3 面圆镜摆件网格短暂换成静电人影材质 2.5 秒 + herald 预告 +
   字幕）、服装库双人影（enter wardrobe：`spawn_shadow` variant=mannequin ×2，人台两侧各一，
   离房消散）、假人头 sound（enter wardrobe 第二条）、档案室磁带 + **假预告**（payload 带
   `fake:true` 的 herald，mode 认领时跳过、到期不生成——「它在骗你开门」）、机房目标点
   （interact power_f3_main，critical：接通 3F 总闸 → 全楼 blackout + 机房段 herald 追猎）、
   化妆间/档案室两盘磁带 pickup、stairwell3 收章（requires 电源 + tape_image）。
   动线：stairwell3→makeup→wardrobe→archive→server→office3b（存档点）→stairwell3 回环。
2. **ch4 下行 +4 条 + act4 反转机制**：`HorrorProgression.gate_unlocked` 读 gates 的
   `requires_act4`——act4 期间带此字段的门**优先按该表求值**，原 `act4_lock` 退化为「act4
   默认反锁」兜底。gate_server 加 `requires_act4: ["power_cut"]`：act4 未切断时保持反锁
   （M0 既有断言 `act4_relocks_server_gate` 继续成立），演播厅 utility 切断总电后反转开门——
   「断电才开」。其余：ch4 开章事件（enter stairwell3 + tape_image）、演播厅回访事件
   （英雄屏切 rec + 字幕由已达成 flag 实时拼玩家动线回顾，如取舍磁带的房间顺序）、
   utility 切断点（interact power_cut，critical）、楼顶曲柄（interact roof_crank，requires
   三盘主线磁带 → ch4 收章）。act4 环境（mode 侧）：全楼屏幕 off、英雄屏 rec、主播冷却强制
   下限档（25 秒，取难度表最低值）。新门 gate_roof（stair 语义：requires 三盘主线磁带全齐）。
3. **finale +3 条 + 双结局**：enter roof 定格事件（`final_stand`：主播同源人影立于天线旁，
   不散）；两交互点 roof_cut / roof_carry（requires 三盘主线磁带 + 准星层 min_chapter=finale
   双门槛）。结局序列（mode 的 `ending` 动作）：cut=定格人影消散 + 全楼 blackout 永久锁定 +
   主播永不再生（stalker_banned）；carry=演播厅 broadcast 永久锁定 + 嘉宾椅**坐姿定格人影**
   （ending_guest，不散）。ending 落盘；主菜单角标见第 5 项。
4. **弹药点位落账**：新增 6 个弹药点位（kind=pickup、gives/amount 数据化）——手枪弹
   equipment 9 + edit 6 + archive 6 + server 6 + meeting1 6 = 33 发，+ P17 首匣 12 = **45**，
   逐章与 `pistol_ammo_by_chapter`（ch1 点位 0 + 首匣 12 / ch2 15 / ch3 12 / ch4 6）全对；
   霰弹点位 stairwell_r 4 + M870 首发 4 = **8**。horror_smoke 断言改写为「点位之和 + 首发
   = 总账」并逐章对账（`m3_ammo_points_balance_ledger`，horror_smoke 30 → **31** 项）。
5. **独立存档落盘**：新 `scripts/horror/horror_save.gd`（HorrorSave）：`user://channel_zero_save.json`
   {version:1, ending, progress:{chapter, room, pos, achieved, act4, ammo, shotgun_ammo,
   has_pistol, has_shotgun, difficulty, consumed}}。存档点扩为两类：楼梯间（既有）+
   **office3b**（data 顶层 `save_rooms`，3F 休息存档点）。到点即 capture_checkpoint 并落盘；
   `apply_caught` 优先读盘恢复、无盘退回内存快照。主菜单（唯一主线改动
   `scripts/ui/main_menu.gd`）：有 progress → 按钮文案「零号频道 · 继续 · <章标题>」，点击先写
   一次性意图文件 `user://channel_zero_continue.flag` 再进模式，mode 启动消费意图并全量恢复
   （章/账/持有枪经既有同步路径 + 导演检查点对齐 + 玩家落位）；有 ending → 标题区角标行
   「零号频道 · 已通关 · 结局：断电/播出」（读不到不显示）；通关落盘时清 progress 只留
   ending，按钮自动恢复新开局。意图文件机制保证直接跑场景/测试实例化 mode 不被旧档污染。
6. **全程贯通套件 finale_smoke**：`tests/horror/finale_smoke.{gd,tscn}`，**21 项全过**
   （注册信息见文末）。覆盖：数据组（40 条/scope/ch3 配比）、全程链双分叉（序章→终章事件链
   真实 notify 驱动：章节按序完成、7 磁带全账、真预告到期 11 次 ≥6、假预告恰 1、gate_roof
   门槛、act4 gate_server 反转、无死锁 critical 全发；carry 分叉经检查点兜底 + 非 critical
   补驱完整跑通）、存档四项（往返/ending 清 progress 留角标/意图一次性/clear_all）、场景组
   八项（新开局/嘉宾椅窗/镜面/双人影离房散/act4 环境/继续恢复/ cut 结局收束/抓获优先读盘）。
7. **嘉宾椅人影档位**：选 **rig 坐姿静态实例**（非剪影版）——新 `scripts/horror/horror_figure.gd`
   与主播共用 HumanoidRig + 同源材质分层 + 同一张静电脸（不滚动，定格件口径），坐姿由 rig
   关节角（髋 ±85°/膝 −80°/根下沉 0.46m）实现。理由：M2.5 结账已裁 rig 就是本作人形唯一
   真源，剪影版会再开一条造型支线；坐姿零新资产。同一 figure 系统同时服务嘉宾椅（直播窗
   内在场、tape_mother 发后散）、服装库双人影、终章定格与 carry 定格。

## 工单 ↔ 数据映射裁决（工单房名/磁带名在 level 数据中不存在处）

| 工单 | 实际落点 | 依据 |
|---|---|---|
| dressing（化妆间镜面） | makeup（mirror_round_lit ×3） | level 实际房间与摆件 |
| prop_storage（道具库） | wardrobe 本房第二条 enter 事件 | wardrobe 即服装道具库（mannequin/clothes_rack 摆件在此） |
| dubbing + tape_voice | tape_makeup（makeup）/ tape_archive（archive） | 7 盘磁带账既定，不新造磁带 |
| tea_room save_point | office3b（编务办公室）→ `save_rooms` | 3F 无茶水间房；编务室作休息存档点 |
| stairwell3 pickup tape_prop | 以 tape_image 为 ch3 主线件收章 | 守 7 盘账；tape_image 本就是主线三盘之一 |
| ch4 预算 ≤5 | 实落 +4（总顶 40 硬约束：25+8+5+3=41 超顶，砍 1 条合并进开章事件） | 事件硬顶优先 |

ch3 scare 配比口径：事件字段 ambient 2 / herald 2 / encounter 3；herald **动作**数 3
（镜面、档案室假预告、机房追猎）。设计目标 环境2/预告3/遭遇3 的「预告 3」按动作数对齐，
「遭遇 3」含镜面（encounter）——镜面记 encounter 是因为它带 herald 追猎尾巴，与设计
「镜面人影」条的遭遇定性一致。

## 首通时长估算账（估算，非实测；真人数据挂验收点 D）

估法：按章统计「关键路径步数」（进房/交互/拾取的必经动作）与「遭遇数」（真预告到期
次数），单步节奏取第一人称恐怖的保守值：普通步（移动+观察+交互）≈1.6 分钟/步、
遭遇步（预告 7 秒 + 巡猎/凝滞/消散或规避一轮）≈3.5 分钟/次、章内探索冗余（回头路、
读字幕、找点位）按关键路径的 25% 加成。

| 章 | 关键步 | 遭遇 | 估算 |
|---|---|---|---|
| 序章 | 5 | 0 | ≈10 分钟 |
| ch1 复电 | 9 | 2 | ≈20 分钟 |
| ch2 直播中 | 11 | 3 | ≈25 分钟 |
| ch3 嘉宾 | 11 | 3 | ≈25 分钟 |
| ch4 尾声（下行回访，已知地图走快） | 6 | 1 | ≈15 分钟 |
| 终章 | 3 | 1（定格） | ≈10 分钟 |
| **合计** | | | **≈105 分钟（区间 90–120）** |

与设计目标（90–120 分钟）对齐。若真人首通显著低于 90：优先在 ch2/ch3 加探索冗余
（点位分散/回访）而非加事件——事件顶已满，加步只能靠既有 40 条的重排与点位布局。

## 验证（沙箱实跑，2026-11-05；Godot 4.7.2 headless）

- 默认六件套：compile 145 / ui 37 / foundation 116 / mission_launch 57 /
  classroom_smoke 11 / tv_station_smoke 11，全过、引擎错误 0。
- 主线回归：unified_arsenal 89 / fps_state 218 / fps_reload 4172，全过逐值不变。
- horror 侧：horror_smoke **31/31**、stalker_smoke **24/24**、finale_smoke **21/21**
  （`[FINALE-COMPLETE] checks=21 failures=0`）。
- 主菜单角标/继续文案：向 user 目录分别写入 ending / progress 两版存档各跑一次 ui
  套件均 37/37（角标行未触发文字压叠审计），验后删档。
- 捕获 4 张（xvfb + opengl3，玩家相机取景）存
  `~/workspace/linear_horror_design/captures_m3/`：g_makeup_mirror（镜面静电占位+字幕）、
  h_wardrobe_figures（双人影夹人台——本批最能说明问题的一帧）、i_roof_cut（天亮+收束
  字幕）、j_studio_carry（broadcast 红光 + 嘉宾椅坐姿定格 + 动线回顾字幕）。

## 留账

- 镜面人影是整面静电噪点占位（首拍过曝已从 1.4 压到 0.8），没有人影**轮廓**——轮廓形
  贴图（或镜面内嵌一个背对的 figure 只渲反射）留 M4 打磨批。
- finale_smoke 的全程链由导演 notify 驱动（事件层全真），不是真人逐帧走位全程——
  「真人从序章玩通到任一结局」仍是验收点 D 的核心项，未被本套件替代。
- 捕获取景统一走玩家相机：图上带 FPS 枪械 viewmodel（与 M2.5 捕获同一固有现象，
  非本批引入）。
- act4 的「演播厅回访字幕动线回顾」按 achieved flag 拼接既有文案片段，不是逐事件
  录像回放；玩家若跳过可选磁带，回顾只提已达成项（设计内行为）。
- 继续恢复时导演 enter_checkpoint 会补发本章前 critical 事件（含嘉宾椅 spawn_shadow），
  人影靠各自 lifetime 在下一帧自清——finale_smoke 已断言该窗外消散行为。

## finale_smoke 注册信息（给集成方）

- 套件名：`finale_smoke`；场景：`horror/finale_smoke.tscn`；完成标记正则：
  `\[FINALE-COMPLETE\] checks=(\d+) failures=(\d+)`；最少检查数：**21**；建议超时：600 秒
  （实测 headless 约 8 秒，含两次完整建图，留足沙箱抖动余量）。
- 注册后 horror 三套合计 31 + 24 + 21 = 76 项；仍不进默认六件套（与 horror/stalker 同口径）。

## 回退

- 数据回退 `data/horror/channel_zero.json` 到 25 事件版即回到 M2.5 行为（新字段
  requires_act4/save_rooms/gives 都是加性，旧码不读）；代码回退删 horror_save.gd /
  horror_figure.gd / finale_* 与 mode/progression/screens 的本批 diff；主菜单回退
  main_menu.gd 本批 diff 一处即可；存档文件删 `user://channel_zero_save.json` 与
  `user://channel_zero_continue.flag` 即净。


---

<a id="channel-zero-m4"></a>

## CHANNEL-ZERO-M4（原 docs\CHANNEL-ZERO-M4.md）

# 《零号频道》M4 打磨收尾 · 结账

分支 `feat/channel-zero-m0`（基点 M3 结账 `83ab1a93`）。本阶段做完后，
《零号频道》M0–M4 全部里程碑收官，状态为「已贯通，待实机验收点 D」。
施工口径：难度/无障碍/章节选择 UI 全部落在 **horror 场景开场覆盖层**
（工单二选一的后者）——主线文件零改动；设置与存档分离，设置落
`user://channel_zero_settings.json`（新增 `scripts/horror/horror_settings.gd`）。

## 交付清单（对工单 7 项）

1. **难度三档**：开场面板可选 平静/标准/直播事故，只改主播冷却
   （读 `meta.stalker_cooldown_sec`：story 75 / normal 45 / hard 25 秒），
   不碰伤害/弹药/遭遇数。mode 启动读 settings 应用；act4 期间仍按
   既有规则取下限（25），无预告模式取上限（75，见第 4 项）。
   断言：`horror_smoke` 三档逐档断言运行时 `stalker.cooldown_sec`。
2. **无障碍四项**（同 settings 文件，开场面板与首次光敏警告卡）：
   - 字幕开关（默认开）：关后字幕文本仍记录（`last_subtitle`）但
     Label 不显示，断言 `subtitle_label_visible()`；
   - 突发音量钳制：`volume_cap_db`（面板循环 0/−6/−12/−20，默认 −6）；
     M4 已把 sound 事件接到主线合成音库（见 5c），钳制真实作用于
     播放音量，断言钳制值与未钳制基线值；
   - 光敏警告：首次以独立场景进入 horror 先弹警告卡，确认写
     `photo_ack` 落盘，二次进入不再弹，断言确认前后 flag 往返；
   - 静电强度档（低/标准）：低档系数 0.45 乘到英雄屏卡能量、主播
     撕裂/脸部增亮、抓获覆膜峰值 alpha（0.95→0.4275），断言三处读数。
3. **章节选择**：数据表新增 `chapter_start_kits`（六章：起始房/起始
   achieved 集合/act4/手枪弹/霰弹/持有枪/已消费点位）。解锁规则=
   存档 ending 非空（全章可选）或 progress 到达过的最高章（含）之前。
   选章经既有 `_restore_progress` 同一路径生效（progression 预置 +
   grant 授予 + 落位该章起始楼梯间/楼顶）。断言（finale_smoke）：
   未通关时 ch3 锁定、通关后全解锁、选 ch3 时 `gate_stair_f3` 已开
   且 `tape_hdd` 在账、落位 3F 标高、选 finale 直达楼顶并可触发结局。
4. **无预告模式**：settings 的 challenge flag，通关（ending 非空）
   后可选。开启后 screens 的预告提交被压掉（pending 恒空、英雄屏卡
   不切 herald 态），被压预告转成 mode 侧的「直接生成」计时：按
   补偿冷却（取三档上限 75 秒）到点走 stalker 新增 `spawn_now()`
   在预告房直接生成。断言（stalker_smoke）：全程无 pending herald、
   英雄屏卡保持 idle、生成真实发生且遭遇计数 +1。
5. **留账销账批**：
   - a 镜面人影轮廓 **已销**：镜面贴图换为程序生成的人形剪影版
     （静电噪点 + 深色人形：头椭圆 + 肩→裾梯形，核心压暗 0.93，
     离线验图人形清晰）。但实拍发现摆件网格是**图集 UV**，纯换
     材质只采样到贴图一角、剪影落不进可见区——最终实现另在每面
     镜子正前方 1.2cm 挂一张全 UV 覆盖 quad 承载同一贴图（英雄
     屏卡同法），事件窗内与原 override 同步显隐；复拍帧
     （`captures_m4/makeup_mirror.png`）人形可辨；
   - b 英雄屏卡悬空 **已销（投影底座方案）**：LED 墙为 ±27° 分段
     曲面、导播墙为平面，两屏贴面几何互斥，统一改「全息投影」
     语言：卡下加投影基座（落本房楼层）+ 光锥（随待机/预告态变色）
     + 卡面细边框。捕获对比图 `captures_m4/hero_card_herald.png`；
   - c 音频接入 **已销（组合方案）**：主线 AudioManager 为程序合成
     音库，无现成广播静电/人声素材；sound 事件按映射接上合成音效
     （金属远响/弹壳/滑套/闷响），录音棚求救声无玩家声线素材，
     用滑哨（未来感）+心跳组合并在此注明；缺素材清单转后续版本
     （见留账表）；
   - d 抓获静电 **已销**：抓获覆膜由纯色 ColorRect 换程序静电
     噪点纹理（256×256，与主播脸同法生成、行扫描暗带），衰减保留；
     M4 审图期间曾真实触发一次抓获，覆膜质感入镜可查
     （captures_m4 首轮 wardrobe_front 误拍帧，未留存，以纹理与
     断言为准）；
   - e 枪托 jab **无害保留（不改码）**：代码证据——`WeaponManager.
     melee_jab()` 为纯动画 tween；近战伤害走 `Player._commit_melee_hit`
     射线（mask 1|4|8|64|128），主播受击 Area 在 32 层不在 mask 内，
     且射线默认不查 Area；近战结算只认 Enemy/BreakableProp/门 meta；
     `EventBus.shot_landed` 仅由 `Weapon._fire_bullet` 发射。故 jab
     对主播零计数路径，无需在归因处排除。
6. **视觉审图批**：图存 `~/workspace/linear_horror_design/captures_m4/`
   （演播厅三态正/侧 6 张、英雄屏预告卡 1、化妆间镜面 1、服装库
   正/侧、楼顶正/侧、主播近景正/侧——主播近景复用 M2.5 的
   `stalker_visual_capture` 专用机位重跑）。审图结论与当场修复见下节。
7. **收尾文档**：本文件 + `docs/FEATURE-MAP.md` 行更新为「已贯通，
   待实机验收点 D」+ `docs/CHANNEL-ZERO-DESIGN.md` 里程碑表
   M0–M4 标完成。

## 视觉审图结论（逐项）

- 演播厅三态：构图与灯光状态正确（blackout 真熄、broadcast REC 氛围）。
  观察项（不修）：blackout 态 LED 大屏摆件自身仍带蓝色自发光——那是
  主线摆件材质，不属 horror 屏幕系统（horror 小屏已按状态表熄），
  与 M2 灯板留账同类，转验收点 D 由用户裁决是否立项。
- 英雄屏卡：预告态橙卡 + 边框可读；光锥首版 alpha 0.055 实拍几乎
  不可见，已提到 0.09 复拍；基座在卡下投影语言成立。
- 化妆间镜面：纯换材质被图集 UV 证伪后改覆盖 quad，复拍帧人形
  可辨（见 5a）；离线贴图原图 `captures_m4/tex_mirror.png`、
  抓获静电原图 `captures_m4/tex_caught.png` 一并留档。
- 英雄屏卡基座：常规视角被主播台遮挡，间隙特写
  （`captures_m4/hero_card_pedestal.png`）证卡面边框与基座在位。
- 服装库/楼顶：人影比例与落位正常，无穿模浮空。
- 取景教训（写给后续审图）：演播厅东南角与服装库东南角在逻辑房界
  内但无楼板（坠街）；预告会把真主播引到静止取景玩家处（抓获入镜）
  ——审图脚本已改「先 ban 主播 + 已验证落点」（`m4_capture3.gd`）。

## 测试总账

- 点名集（默认六件套 + arsenal/state/reload + horror 三套）全绿：
  compile 145 / ui 37 / foundation 116 / mission_launch 57 /
  classroom_smoke 11 / tv_station_smoke 11 / unified_arsenal 89 /
  fps_state 218 / fps_reload 4172 / horror_smoke **39** /
  stalker_smoke **25** / finale_smoke **23**（均为检查数，失败 0）。
- `--all` 全量一次：70 套（不含 import）、总检查 132,270，69 套
  通过；唯一红 `m870_fps_arms` 1/1732（断言 “J inspect input
  reaches director”）——主线 M870 视图模型领域的**既有基线红**
  （包二结账与历次全量均有记录），与本模式无关，按工单只列不修。
- 检查数变化与 SPECS 底线新建议值（已同步落 `tests/run_regression.py`
  并复跑确认）：horror_smoke 31→**39**、stalker_smoke 24→**25**、
  finale_smoke 21→**23**。新增断言：horror +8（设置往返/kits 覆盖/
  kits 自洽/难度三档/字幕开关/光敏确认/静电档抓获 alpha/音量钳制）、
  stalker +1（无预告组）、finale +2（章节解锁规则/选章直达结局）。

## 全阶段留账最终去向表

| 留账 | 来源 | 去向 |
|---|---|---|
| 镜面人影轮廓（整面静电占位） | M3 | **已销**（M4 5a，人形剪影贴图） |
| 英雄屏卡悬空 0.9m | M2/M3 | **已销**（M4 5b，投影基座+光锥+边框；曲面墙贴面方案否决理由见上） |
| sound 事件无声（占位） | M2/M3 | **已销**（M4 5c，接主线合成音库） |
| SOS 求救声无玩家声线素材 | M4 评估 | **后续版本**（需录制/合成玩家声线；现为滑哨+心跳组合） |
| 抓获覆膜纯色块 | M2 | **已销**（M4 5d，程序静电纹理） |
| 枪托 jab 命中主播之虑 | M3 | **已销**（M4 5e，代码证据判无害保留；knife jab 同路径同结论） |
| 英雄屏真第二相机（现为意图卡） | M1 起 | **后续版本/D 点**（需第二视口渲染预算评估，沙箱软件渲染不足以验） |
| 真人从序章玩通任一结局 | M3 | **验收点 D**（云端期以捕获图代凭证） |
| 首通时长实测（估算 ≈105 分钟） | M3 | **验收点 D** |
| 主播脸部滚动/消散撕裂实机观感 | M2.5 | **验收点 D**（沙箱仅静帧摆拍口径验过） |
| blackout 态 LED 大屏摆件自发光 | M4 审图新发现 | **验收点 D 裁决**（主线摆件材质，是否立项治理） |
| 出生持主线步枪视图（horror 逻辑无枪、视图模型为主线默认） | M0 起 | **验收点 D 裁决**（逻辑断言已钉无枪开局；视图口径属主线 FPS 资产） |

## 新增/改动文件

- 新增：`scripts/horror/horror_settings.gd`、`tests/horror/m4_capture.gd`
  （全套首轮）/ `m4_capture3.gd`（修正落点+ban 主播的最终口径）/
  `m4_capture5.gd`（镜面 quad 与英雄屏卡终帧）/ `m4_capture6.gd`
  （基座特写）/ `m4_texdump.gd`（贴图离线验）、本文件。
- 改动：`scripts/horror/horror_mode.gd`（设置应用/难度/章节选择/
  无预告调度/开场覆盖层/sound 接音/抓获纹理/英雄屏投影化）、
  `scripts/horror/horror_screens.gd`（预告压制口）、
  `scripts/horror/horror_stalker.gd`（`spawn_now`、静电强度系数、
  镜面剪影与抓获静电贴图）、`data/horror/channel_zero.json`
  （`chapter_start_kits`）、三套 horror smoke（检查数见测试总账）、
  `docs/FEATURE-MAP.md`、`docs/CHANNEL-ZERO-DESIGN.md`。
- 主线文件：**零改动**（UI 走工单允许的 horror 场景覆盖层方案）。


---

<a id="channel-zero-m5"></a>

## CHANNEL-ZERO-M5（原 docs\CHANNEL-ZERO-M5.md）

# 《零号频道》M5 收口轮结账（2026-11-14）

> 范围：制作人三条实机反馈——①字幕被枪的显示层盖住 ②要不破坏氛围的任务引导
> ③可以切换装备。纯呈现层收口，事件链/门禁/主播规则一概未动。

## 交付

| 项 | 落点 | 说明 |
|---|---|---|
| 字幕压枪 | `horror_mode.gd` `_setup_ui` | `HorrorUI` CanvasLayer **layer 1 → 6**：视图枪渲染在层 5（`viewmodel_rig.gd` canvas.layer=5），字幕/提示/卡片必须压枪；仍低于主线 HUD(10)/命中(11)。字幕与交互提示加暗描边（比底板更不抢氛围），亮墙/枪身前可读。抓获静电覆膜同层受益（不再被枪穿帮）。 |
| 节目单引导 | `channel_zero.json` `objectives` 表 + `horror_mode.gd` 引导卡 | 15 步主线脊柱（签到→复电→直播→嘉宾→尾声→终章）折叠成左上角「今晚节目单」卡：主线一行（▶ 提亮）+ 后续一行（暗）。定位=广播语境的节目流程单，不是任务追踪器；开始面板新增「节目单引导」开关（默认开，`HorrorSettings.guide`）。 |
| 值班装备卡 | `horror_mode.gd` `_build_equip_card` | 左下角：已授予武器 + 键位号（=真实键位 2/3）+ 弹匣/备弹读数 + 当前枪高亮。恐怖模式没有主线 HUD，而弹药是设计 3.5 的稀缺资源——看不见就没法做经济决策。无枪不出卡。 |
| 切枪循环 | `weapon_manager.gd` `_cycle_slot` | `weapon_next`/`weapon_prev`（滚轮上下）只在**启用槽位**间轮转：恐怖模式未授予的枪不挡循环（旧口径从手枪滚滚轮被禁用的步枪槽卡死）；`weapon_prev` 原先注册了输入但没接线，补上。主线全开时轮转结果与旧版逐字一致。 |
| 无枪期手持手电 | `flashlight_hand.gd`（新）+ `horror_mode._refresh_unarmed_view` | 开局无枪却端着没子弹的 AKM：FpsDirector 装配时就 `_enter` 点亮步枪视图，`w.visible=false` 只藏旧路径 Weapon 节点。现在无枪期把 holder 下全部枪件收起、换程序化手电筒+拳握（VM_LAYER 只进视图相机、挂 vm.holder 吃摆动；镜面/头部光溢出跟 `Player.flashlight_on`）；持枪后只收手电，真视图由切枪机构自己点亮（本函数只做减法，不代亮视图——多枪视图同亮是事故）。构图三拍教训：拳不能贴相机（透视放大成板）、筒轴不能顺视线（压缩成团，抬 38° 给侧影）、镜面朝外要靠头部光溢出读开关。 |
| 房间门牌 | `room_plaques.gd`（新） | 任务文本说「配电线缆间」玩家却认不出哪扇门——按现实门牌在门洞旁挂房名牌：写「门后那间房」，挂进门前一侧右手法位，corridor*/street 通道不挂牌，36 块。择位两级避让：物理射线探墙贴墙（门叶层 4 不算挡）+ 摆件世界 AABB 判遮挡换侧（decor 纯视觉无碰撞体，射线看不见——d_utility 右侧实测被吸音板挡牌，实拍逮住）。牌面暗金属板+浅色描边房名（Label3D 未光照，暗场可读）。 |

## objectives 表口径（数据即真值，非程序可改）

- 字段：`id` / `chapter` / `text` / `done`（**任一**键达成即完成）。
- done 键三命名空间：`ending`（结局伪键）/ `ch:x`（章节已越过，由 current_chapter
  或 completed_chapters 推导）/ 其余 = 进程键 achieved ∪ 已消费交互点 ∪ 已触发
  事件 id（存档恢复后 critical 事件由 enter_checkpoint 补发，consumed/achieved
  在盘上，跨会话一致）。
- **缺件回落是软锁防线**：`gate_roof` 要三盘主线磁带（含母带），母带只在二章
  演播厅——玩家跳过它时节目单主线会先喊「演播厅 · 母带（上楼顶要用）」再放行三楼线。

## 表现力轮（2026-11-15，`621ad7ee`）

| 项 | 落点 | 说明 |
|---|---|---|
| 雪花屏 | `screen_fx.gdshader` + `screen_fx.gd` | 11 张实体屏贴脸屏面，状态表驱动（off/static/programme/rec）；时间驱动 ALU 噪点+扫描线+滚条，静电只在屏面；无障碍档缩雪花量。 |
| 纸张阅读 | `paper_tex.gd` + `documents.json` | 8 份文档渲染到纹理、11 张桌面/地面散纸；kind=read 交互点（不消费可反复读）+ 全屏阅读面板。 |
| 真监控 | `cctv_feed.gd` | 走廊×3+大厅 4 路 160×90 灰白馈源，2×2 挂保安室监控墙+值班室监视器 1 路；阴影图归零（`positional_shadow_atlas_size=0` 实证可用）、cull 只留结构+角色、离层整台停渲。 |
| 枪械摆台 | GunKit 世界态 | P17/M870 侧躺拾取点桌面，拾取收枪、回滚退枪。 |
| 假镜 | 镜面玻璃 quad + ReflectionProbe | 化妆间镜面常驻金属玻璃（探针环境反射），人影事件换剪影面散场换回。 |

坑两条：`look_at` 不在树里抛 Node not inside tree（用 `look_at_from_position`）；headless 渲染是 dummy、`frame_post_draw` 不发会死等卡建图（纸面 headless 给占位色、post_draw 有界等待）。guard.monitor1 吃真馈源不叠雪花面（同位 z-fight）。

## 门禁（2026-11-14 本机实测，全部 0 引擎错误）

- 恐怖三套件：horror_smoke **50/0**（38 旧 + 12 新 M5 断言）、stalker_smoke 25/0、finale_smoke 23/0。
- 快速六件套：compile 147 + ui 37 + foundation 116 + mission_launch 57 + classroom 11 + tv_station 11 = 379/0。
- 共享文件影响面：verify **842/0**、fps_state 218/0、fps_director 104/0、tdm 198/0。
- 实拍验收：`_scratch/cz_ui_after2/` 四帧（字幕压枪/装备卡双枪/交互提示），场景化探针
  `res://_scratch/probe_cz_ui/cz_capture.tscn`。

## 坑（本机实证，都写进了代码注释）

1. **`director.has_slot` 只有 FpsDirector 有**——M870Director（泵动管线）没这接口，
   对缺失方法直接调用抛 SCRIPT ERROR（horror_smoke 首跑逮住：`_cycle_slot` 刀槽判定
   炸掉后滚轮回退半途而废）。`_knife_slot_live()` 先 `has_method` 探测；同款调用在
   `weapon_knife` 分支与 `_switch_to` 刀槽守卫共三处，已全部换用该口。
2. **`--script` 模式在本机不可靠探针**：脚本里有 lazy 编译错（如 `PanelContainer`
   赋给 `VBoxContainer` 类型变量）时 `run()` 整个不执行且无报错，表现为「引擎挂死
   无输出」；`print` 还走 stdout 缓冲、进程被 timeout 杀掉即全丢。**探针一律场景化
   （.tscn 主场景 + Node 脚本）+ 进度走 printerr + 墙钟看门狗 + 完成看文件标记**。
3. **抓获回滚既有缺口（`7096eebd` 已修）**：`apply_caught` 把 progression
   回滚到存档点 achieved，但导演 `_fired` 与 `_consumed_interact` 原先不回滚——
   在「互动过关键节点（如合闸）→ 尚未走到下一个楼梯间存档点 → 被抓」的窗口里，
   该节点成就被回滚掉且事件永不重发，`ev_c1_follow` 的 requires 从此不可满足=
   章节链卡死。修法=三态同点回卷：快照补全 fired+consumed（内存/磁盘同），
   `HorrorDirector.restore_fired` 整体替换，apply_caught 两支走
   `_rollback_event_state`；旧存档无 fired 键只回 consumed（下次落盘自愈）。
   契约 `m5_caught_rollback_keeps_events_consistent`（激活→抓获→回卷→再激活）。

## 未验收

- 实机手感：节目单卡位置/透明度、装备卡观感、滚轮切枪手感、字幕描边浓度（截图过
  一轮视觉，最终定标在实机）。
- 开始面板「节目单引导」开关实机点验。

