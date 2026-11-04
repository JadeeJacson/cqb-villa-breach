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
