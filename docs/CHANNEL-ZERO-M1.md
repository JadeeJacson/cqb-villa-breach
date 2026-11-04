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
