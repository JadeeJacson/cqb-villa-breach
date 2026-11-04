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
