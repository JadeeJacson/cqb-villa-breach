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
