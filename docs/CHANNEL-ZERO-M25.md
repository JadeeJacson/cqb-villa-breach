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
