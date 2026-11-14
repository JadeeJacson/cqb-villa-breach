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
