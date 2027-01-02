# 武器规格总卷（契约 × 路由 × 各枪接口）

> 2026-11-15 物理归并，**内容零丢失**：各文档原文逐字保留，按主题分章。WEAPON-ROUTING（11-03 十二枪权威）为首章；旧口径标时间线不改写历史。
> 原文件名以章节标题标注，旧引用对应本卷同名章节锚点。

## 目录

- [WEAPON-ROUTING-2026-10-25](#weapon-routing-2026-10-25)
- [WEAPON-ASSET-CONTRACT-V1](#weapon-asset-contract-v1)
- [WEAPON-REALISM-V1-INTERFACE](#weapon-realism-v1-interface)
- [AK 第一人称模型与动作](#ak47-classic)
- [P17 第一人称 G17 V2](#p17-g17-v2)
- [WEAPON-PISTOL-V1](#weapon-pistol-v1)
- [WEAPON-SHOTGUN-REALISM-V1](#weapon-shotgun-realism-v1)
- [WEAPON-SMG-REALISM-V1](#weapon-smg-realism-v1)
- [SQUARE-REFLEX-LIBRARY-V1](#square-reflex-library-v1)

---

<a id="weapon-routing-2026-10-25"></a>

## WEAPON-ROUTING-2026-10-25（原 docs\WEAPON-ROUTING-2026-10-25.md）

# 武器×动作×配件 生产路由检查表（D2 推广切片）

M4A1 接入后，正式枪表共十四把，全部免解锁。
旧存档 `ar15→ak`、`ar_longrail→ar15` 一次性迁移（`loadout.id_version`）。
抑制器与三倍镜仍按战绩解锁，枪械不再有任何门槛。模型实验室通过 ≠ 生产通过。

## 生产路由矩阵（fps_director / m870_fps_director 实际行为）

| 武器 id | model_kind | 生产第一人称路径 | 装填/枪机 | 显式不适用 |
| --- | --- | --- | --- | --- |
| ak | rifle | [AK 经典外观](#ak47-classic) + `fps_ak47_view` | 两段换弹，空仓拉柄 | `CQB_AK_V4=1` 回退 |
| ar15 | rifle | **AR 专属**：`fps_ar_view`（family=ar）+ `fps_ar_profile` + snapshot 换弹 + 上膛 | 上膛 ✓ | — |
| ar_longrail | rifle | AR 视图，共用 ar15 动作 | 直插、上膛 | — |
| m4a1 | rifle | [独立枪体、手套和机械瞄具](M4A1.md)，走 FpsDirector | 有弹与空仓检视、直插、枪机释放、机瞄换弹 | 不可换光学镜 |
| br01 | rifle | **AR 专属**：`fps_ar_view`（family=br01）+ `fps_ar_profile` | 上膛 ✓ | — |
| qbz | rifle | **AR 专属**：`fps_ar_view`（family=qbz）+ `fps_ar_profile`；realism_v1/qbz 自带翻起式机械瞄具 + 嵌入折射镜 | 上膛 ✓ | 视图只支持 sq01 系附件镜 |
| scar_l | rifle | AK V4 视图 + `Profiles.ak()`（容量/射速/换弹倍速按 data 覆盖） | 摇滚弹匣 | scar_l_v1 世界模型是 NPC 级单文件资产（无 WPN 锚点/模块），不进 AR 专属视图 |
| cs01 | smg | **CS01 专属**：`fps_cs01_profile` + snapshot 换弹 + 上膛 | 上膛 ✓ | — |
| vk9 | smg | **VK9 专属**：`fps_smg_view`（realism_v1/smg 模型 + V4 手）+ snapshot 换弹 + 上膛 | 上膛 ✓ | 挂附件瞄具时隐藏自带觇孔 |
| m870 | shotgun | **M870 专属**：`m870_fps_director`（泵动机、管式装填、64°→72° 视图） | 泵动 ✓ 管式 ✓ | — |
| m870_realism | shotgun | **M870 专属**：`realism_m870_model` 适配器 + 同一导演/视图，带 hip/ads 呈现偏移 | 泵动 ✓ 管式 ✓ | 与 m870_user 为两套独立美术 |
| m490 | sawed | **特殊视图**：`fps_special_view`（family=m490，special_v1 模型 + M870 手部参考系）+ 折转铰链 | 折转 ✓ | 无独立装填手部时间轴（复用 M870 掌心参考） |
| ir40 | launcher | **特殊视图**：`fps_special_view`（family=ir40）+ 五巢转轮逐发推进 | 转轮 ✓ | 同上 |
| p17 | pistol | [G17 V2](#p17-g17-v2) + `PistolProfile` | 滑套 ✓ | `CQB_PISTOL_V4=1` 回退 |
| 匕首 | knife | 刀视图 + `KnifeProfile` | — | — |

## 口径与解锁

- 枪械选择：`GameState.gun_choices()` 返回槽内全部 id（9/3/2），`gun_id()` 只校验目录与槽位。
- 存档迁移：`loadout.id_version < 1` 时执行一次 id 与 per-gun 配件键迁移；新版本号写入后不再迁移。
- `UNLOCKS` 只保留 suppressor / scope；结算不再产出枪械解锁。
- 瞄具：m4a1 固定机械瞄具，ar15 / ar_longrail / br01 / qbz / cs01 / m490 / ir40 固定红点（视图只支持 sq01 系）；ak / scar_l / vk9 / p17 / m870 / m870_realism 走 per-gun 配置（红点或三倍镜）。
- 机械瞄具：`realistic_weapon_asset.set_optic()` 在挂附件瞄具时隐藏 `*Sight*` 网格，`none`/`embedded` 时恢复；判据在 `tests/ar/verify_ar_fps.gd` 与 `tests/smg/verify_vk9_fps.gd`。

## 通用运动层

- 镜头滞后、走步、起跳/落地、受击等上层反馈：`fps_pose_pipeline` + `fps_gdq_layers`。
- FpsDirector 管理的多种视图天然共享；M870 导演已补 `yaw_rate/pitch_rate/vy` 输入与 `on_jump/on_land` 事件，并跟随 `GameState.fps_feel` 开关 GDQ 层。
- 各枪装填/枪机动作保持差异：AK 摇滚弹匣、AR/BR01/QBZ/CS01/VK9 直插+上膛、M870 泵动逐发、M490 折转、IR40 转轮、P17 滑套。

## 回归锚点

`fps_m4a1`（M4A1 动作与结算）、`unified_arsenal`（路由/接触/三槽切换/存档迁移）、`fps_ar` 97、`fps_cs01` 97、
`fps_vk9` 97、`m870_fps_arms` 1732、`m870_action_machine` 60、`m490_break` 13、`ir40_drum` 8、
`d3_attachments` 16、`verify` 824、快速四件套 319。资产侧 `verify_realistic_weapons` 7462 项
（含 qbz 装配/瞄具互斥/机械瞄具开关）、`content_hub/verify_roster` 59 项（Z 键切 QBZ）。逐枪同构图实拍：
`tests/render_unified_arsenal.tscn`（输出在工程外 `_scratch/weapon-unified-visual-*`）。


---

<a id="weapon-asset-contract-v1"></a>

## WEAPON-ASSET-CONTRACT-V1（原 docs\WEAPON-ASSET-CONTRACT-V1.md）

# 枪械资产契约 V1（建模 × 第一人称）

本文是新枪、重制枪和附件接入的默认检查框架。目标是复用接口并保证第一人称可接入，不要求所有枪机械结构相同，也不要求原型阶段一次做完全部内容。与制作人后续明确决定冲突时，以新决定为准并在 PR 中记录例外。

## 一、规则强度

|级别|含义|处理方式|
|---|---|---|
|必须|所有可持枪资产都需要|缺失即接口失败|
|按能力必须|枪确实具备该能力时需要|不具备时明确写 `not_applicable`，不造假节点|
|接入门槛|进入正式第一人称前需要|美术原型可以延期，但不可宣称已接入|
|建议|画质、维护或性能改进|按项目阶段与收益取舍|

允许临时 fallback 的前提：有明确警告、位置集中登记、测试覆盖，并在该枪转为正式第一人称资产前消除。禁止把散落在导演、动画和特效脚本里的每枪魔法偏移当长期方案。

## 二、所有枪的最小契约

**必须：**

- 米制、根缩放 1、Godot 运行时轴为 `+X` 右、`+Y` 上、`-Z` 枪口。
- `WPN_Body` 是枪体语义根；根与枪体默认 identity。
- `WPN_Grip_R`：主手接触参考，不等于已经解算的手掌旋转。
- `WPN_Muzzle`：枪口焰、曳光和抑制器链路的权威起点。
- `interface.json` 写明接口版本、锚点父级与局部变换；加载器验证，而不是只靠文档。
- 外观网格、活动节点、附件和游戏数值分层；美术模型不拥有弹药或射击结算。

**接入第一人称前必须：**

- 至少提供腰射、ADS、开火、换弹/装填、切枪和冲刺的适配结论；不适用的动作显式说明。
- 在项目实际视图相机、近裁剪面和目标 FOV 下检查轮廓、穿模和遮挡；75° 是当前 V4 AK 标定值，不是所有武器不可改的常数。
- 枪身整体姿态只能有一个最终写入者；状态机管时序，`Weapon` 管弹药/弹道，视图管手与可见部件。
- 主手/副手接触、镜片中心和动作构图分别标定，不能为了对齐瞄具直接拉伸骨骼或改全局手臂比例。

## 三、按能力必须的接口

|能力|所需接口|说明|
|---|---|---|
|可拆弹匣|`WPN_Magazine`、`WPN_Magwell`、`WPN_MagazineSeated`、`WPN_MagazineOut`、`WPN_MagazineGrip`|内部管式弹仓、转轮或逐发装填可使用各自契约，不强制伪造盒式弹匣|
|会抛壳|`WPN_EjectionPort`|位置落在可见抛壳窗；局部 `+X` 为默认抛出方向。无抛壳设计可标 `not_applicable`|
|可装光学瞄具|`WPN_OpticSocket`|枪只提供插槽；瞄具从共享目录实例化，不复制一份到每把枪|
|可装枪口附件|`WPN_Muzzle` + 附件长度/口端规则|效果起点随消音器等附件移动到真实可见口端|
|有可见往复件|独立语义节点，如 `WPN_ChargeHandle`、`WPN_Bolt`|只为实际可见/会动的部件建节点；节点名不代表必须制作完整机械内部|
|有枪托贴肩|`WPN_StockContact`|无枪托武器可省略，并在持枪配置中声明|
|需要副手支撑|`WPN_Support_L`|手枪双手握持可采用专用双手接口，不强求步枪护木位置|
|有机械/光学瞄准线|`WPN_SightRear`、`WPN_SightFront` 或附件 `OPTIC_Aperture`|两点不得退化重合；真正 ADS 以当前所选瞄具镜片/孔径为准|

同一节点可以被第一、第三人称共同读取，但允许不同表现层使用不同网格、LOD、动画和材质。差异必须留在适配数据中，不能改变语义名称。

## 四、附件复用规则

- 武器端只保存标准插槽；附件端保持 identity 根和自己的挂点/孔径数据。
- 安装后的局部变换默认为 identity。确需转接座时，转接座本身作为可复用附件登记，不把偏移塞进某个 FPS 脚本。
- 必须支持“无附件”状态；不可因卸下瞄具连带删除枪口、照门、导轨或机匣细节。
- 共享附件可限制兼容族或插槽类型；“可复用”不等于所有枪无条件可装。
- 选择瞄具后，第一人称 ADS 从实际附件读取镜片中心/孔径；枪体的旧瞄准线只做机械瞄具或 fallback。

当前登记入口是 `scripts/weapons/weapon_attachment_catalog.gd`；方窗瞄具使用 `WPN_OpticSocket`，其自身提供 `OPTIC_Mount`、`OPTIC_Aperture` 和 `LensReticleSurface`。

## 五、第一人称适配边界

- **FOV 与眼距可按枪/瞄具标定。** 当前 AK 为 75° 和 127mm 眼距；新枪不得机械复制数值，应通过武器 profile/附件数据记录。
- **动作时序由 profile 定义。** 换弹类型、提交点、枪机动作因枪而异；不能强迫霰弹、转轮或弹链武器套用 AK 弹匣时间轴。
- **IK 与烘焙动画可混用。** 最终必须满足接触误差、骨长/缩放不漂移和无明显穿插；不强制所有枪采用同一种制作法。
- **活动件按可见收益制作。** 第一人称能看到且影响读感的枪机、拉机柄、弹匣优先；不可见内部机构不作为模型完成门槛。
- **效果锚点优先于估值。** 第一人称导演优先复用模型的 `WPN_Muzzle` 与 `WPN_EjectionPort`；只有旧资产可使用带警告的集中 fallback。
- **两种视图分别验收。** 第一人称通过不自动证明第三人称、世界掉落模型或 AI 持枪正确，反之亦然。

## 六、分阶段完成定义

### A. 美术候选

必须通过单位、轴、命名、层级、网格/材质、来源与静态结构检查。允许尚无手部动画、光学 shader 或完整活动件，但缺项必须列出。

### B. 第一人称候选

在 A 基础上，必须验证：视图加载、主副手接触、ADS 进出、所选瞄具、枪口效果、抛壳（若适用）、弹匣/装填动作、切枪与近裁剪。修改手臂偏移或换弹构图时同时跑基础视图与 V4 视图。

### C. 生产可用

在 B 基础上，完成正式状态机/弹药结算接线、取消与打断、空仓差异、附件切换、第一/第三人称组合检查、目标平台画面与性能检查。所有 fallback 必须清零或被制作人明确接受为长期设计。

## 七、最小验收清单

- [ ] 必须锚点存在、父级和局部变换正确；条件锚点与能力声明一致。
- [ ] 无附件、至少一个兼容附件及不兼容/缺插槽反例均有覆盖。
- [ ] 枪口和抛壳来自模型锚点；附件改变口端时效果同步移动。
- [ ] ADS 使用当前附件光学中心；不同 FOV/宽高比下无遮挡或明显漂移。
- [ ] 活动件与手部动作只有一个写入者；取消、切枪和死亡能复位。
- [ ] 弹匣或装填提交点与真实弹药结算一致。
- [ ] 腰射、ADS、开火、换弹、冲刺和切枪抽样看图；视觉验收与 headless 结构测试分别记录。
- [ ] 未完成项、fallback、目标平台与性能结论不被测试通过掩盖。


---

<a id="weapon-realism-v1-interface"></a>

## WEAPON-REALISM-V1-INTERFACE（原 docs\WEAPON-REALISM-V1-INTERFACE.md）

# 写实外观候选 V1：AR / AK 接口

> 当前通用制作规则见 `WEAPON-ASSET-CONTRACT-V1.md`。本文保留 realism-v1 的接口历史；精确数值以各枪当前 `interface.json` 为权威。

旧 carbine-v1.0 保持原样；这两把枪为独立外观候选，不是可静默替换的生产枪，不改人物/骨架。新接口命名空间 realism-ar-v1 / realism-ak-v1。未来改变尺寸、原点或锚点必须在 PR 显式记为接口变更。

## 坐标、原点与读取

- 单位米；Blender +X 右 / +Y 枪口 / +Z 上；Godot +X 右 / -Z 枪口 / +Y 上。源根与身体根为单位基准、无缩放。
- 原点为本候选握持区域基准，不宣称严格等于人物手掌几何中心。锚点旋转基底为 identity；是位置/视线参考，不是已解算的手部骨骼姿态。
- AR 当前保留十个基础 WPN_ Empty；AK 在此基础上增加 `WPN_OpticSocket` 与 `WPN_EjectionPort`，共十二个。core.gltf 保留语义树，其他四个标准 glTF 分件由 Asset 放入原 ART_ 节点。兼容旧包时加载器可按合同补语义锚点，但正式重建应直接导出。
- WPN_Body 和 WPN_Magazine 同级；独立外部 WPN_ChargeHandle（AK 还有 WPN_Selector）供未来动画，当前未制作它们的动作。
- 弹匣完全装入：Godot (0,-0.040,-0.108)、单位基底；展示向量 (0,-1,0)、距离 0.240m，末位 (0,-0.280,-0.108)。这不是 AK 真实装配路径或完整换弹验收。

## 锚点（局部 Godot 米）

|名称|父节点|AR 坐标|AK 坐标|
|---|---|---|---|
|WPN_Grip_R|WPN_Body|[0.022, -0.005, 0.018]|[0.022, -0.005, 0.018]|
|WPN_Support_L|WPN_Body|[-0.029, 0.027, -0.245]|[-0.027, 0.018, -0.255]|
|WPN_Magwell|WPN_Body|[0, 0.02, -0.108]|[0, 0.02, -0.108]|
|WPN_MagazineSeated|WPN_Body|[0.0, -0.04, -0.108]|[0.0, -0.04, -0.108]|
|WPN_MagazineOut|WPN_Body|[0, -0.28, -0.108]|[0, -0.28, -0.108]|
|WPN_Muzzle|WPN_Body|[0, 0.064, -0.521]|[0, 0.054, -0.511]|
|WPN_StockContact|WPN_Body|[0, 0.053, 0.289]|[0, 0.013, 0.347]|
|WPN_SightRear|WPN_Body|[0, 0.148, 0.075]|[0, 0.150, -0.046]|
|WPN_SightFront|WPN_Body|[0, 0.148, -0.1]|[0, 0.150, -0.447]|
|WPN_MagazineGrip|WPN_Magazine|[-0.024, -0.04, -0.025]|[-0.024, -0.04, -0.025]|
|WPN_OpticSocket|WPN_Body|—（AR 接入共享瞄具时添加）|[0, 0.1066, -0.015]|
|WPN_EjectionPort|WPN_Body|—（AR 接入抛壳表现时添加）|[0.029, 0.078, -0.045]|

## 实际运行时总包围盒

下表包含装入弹匣；源文件另在 interface.json 分别记录枪体/弹匣包围盒。不是现实制造尺寸。

|候选|网格 / 三角形|总尺寸 X/Y/Z（米）|最小点 X/Y/Z（米）|
|---|---|---|---|
|AK|102 / 25576|[0.090, 0.275, 0.86125]|[-0.031, -0.105, -0.511]|
|AR|117 / 33492|[0.071, 0.334, 0.809]|[-0.034, -0.1545, -0.521]|

人物手指/贴肩/眼瞄、动画事件/reparent、生产第一/第三人称整合仍须联合验收。AR 镜片为候选表面显示，不是已经验收的 ADS 光学/准星。


## 2026-10-15 追加：Character V2 × AK 动作联调（Draft）

制作人已指定使用 AK；别墅由另一 agent 并行推进，本支线不修改其地图/任务/分支。工作分支 `feat/character-v2-ak-action-integration` 基于 PR #7 `4dca0e4`，以 PR #7 分支为 stacked Draft base；未合并 main，武器/人物原资源与生产 Enemy/Buddy/Hitboxes 未改。

已实现独立 V2 持 AK、低准备/抬枪、两骨接触 IK、旧匣摇出/收纳/新匣挂入摇锁、父节点归属、一次性库存 demo 和拆匣前取消。程序化动作，不是新 Blender clip 或生产接入。详见 人物×AK说明 与 QA日志。

冷启动独立验收4521/0；实际722姿态的枪体网格顶点穿透候选0，故意穿透负例15条且exit1；6张实际Godot截图已查看归档。未验收完整表面接触/ADS/站蹲移动混合/生产射击弹药/Windows/全游戏；手指包握、肩颈蒙皮和弹袋位置有可见问题，故保持Draft。此条不改别墅优先级，不把旧历史状态覆盖成当前游戏进度。


## 2026-10-15 追加：第一人称 AK 红点阶段一（Draft PR #11）

制作人已同意先制作第一人称红点瞄准，并要求阶段性PR与GIF。`feat/fps-ak-reddot-stage1`从PR#10分出，stacked base为PR#10，仍间接依赖PR#7；未合并main、未修改别墅或生产玩家/弹药。

独立第一人称袖子/手套、Blender脚本烘焙0.4秒举放镜、新增红点附件与实际镜片shader已实现。冷启动80977逐采样断言/0失败；真实240帧录制、143帧红点像素检查通过，GIF由同一实际帧生成。大部分断言是逐骨位移/缩放，不代表80977种功能；脚本烘焙不等于人工精修动画。首轮关键帧/红点/纹理导入失败保留。

详见 git 历史（FPS-AK-STAGE1）和 QA证据。手指/手腕及镜架仍需精修；第一人称换弹、开火/弹药、正式玩家接入、走跑蹲/碰墙、Windows与全游戏回归未完成，整体保持Draft。GIF在Notion进度页交付。此条不改变别墅并行制作分工。


## 2026-10-15 追加：方窗红点直装与127mm近眼ADS（阶段二 / Draft）

`feat/fps-square-reflex-integration-20261015`以素材PR#12的617d0a7为基线，间接依赖#11/#10/#7；门槛先提交c5705c3。两款方窗已接入原独立FPS lab，默认SQ02细边框、1/2切换SQ01/SQ02；取消旧侧架/立柱/悬臂，防尘盖顶轨低夹座直装。实际镜片眼距254→127mm，两相机75°FOV不变；原FPS几何派生重烘焙0.4秒/60Hz可编辑举镜，原人物/AK资源不改。

本轮官方Godot4.7.2新目录冷导入0error/0warning、81127逐骨/接触检查和1915方窗/距离/运动/近裁剪检查均0失败；两手挂点≤0.2363mm，IK前回导≤0.8639mm，60Hz最大关节单步30.414mm≤35mm。多数是逐骨采样，不是83042种功能。真实360帧/12秒中200个明确光学状态像素通过；首轮14帧纵向UV符号失败完整保留，修shader后同门槛重录。150mm错距离代码负例正确exit1。

GIF20fps/240帧与MP4原30fps/360帧均由同一真实帧序列生成，原生手臂源另开验证；同世界视角75°FOV新旧对照随Notion进度页交付。Linux llvmpipe、补光/Dummy音频、确定性采样，各录制VSync warning保留，不是实时性能或Windows4060/完整游戏通过。

手套袖口/手指/手腕仍粗糙，第一人称换弹/开火/弹药/生产接入/行走蹲/碰墙/目标GPU与主游戏全量未验收；继续Draft、不合并main，不动别墅并行分工。阶段说明FPS-SQUARE-REFLEX-STAGE2，实证QA。历史记录仅追加，二进制.blend通过原生附件交付，不冒称Git LFS链已完成。


## 2026-10-16 追加：第一人称手部精修 + AK 战术换弹（阶段三 Draft checkpoint）

- 独立实验室成果，**非正式游戏整合**；分支 `feat/fps-hands-reload-20261015`，Draft PR #15（base 为 PR #14 分支，不合并 main）。生产 Player／弹药／Enemy／Buddy／Hitboxes 未改，骨架／rest／骨长／缩放／武器接口未改。
- 结果：verify 4172/0；冷隔离验收通过且早 seat 变异体按预期失败；阶段二 81127/1915 原样通过、150mm 负例失败；手部 H1/H2/H4/H5 通过，**H3 ADS 袖口未达标（右0.568／左0.679，门槛0.70）**；真实 Godot 连续录制 330 帧审计通过（llvmpipe 软件渲染，唯一 warning 为 V-Sync）。
- 换弹为 GDScript 标定时间轴 + IK，不是 Blender 烘焙；未借用旧第三人称换弹。详见 `docs/FPS-HANDS-RELOAD-STAGE3.md` 与 `docs/qa/fps-hands-reload/`。
- 武器接口影响：弹匣在换弹时换父节点（保持世界姿态），读取既有接口挂点，未改 `interface.json`。


---

<a id="ak47-classic"></a>

## AK 第一人称模型与动作

在主武器槽选 **AKM**（内部 ID 为 `ak`）。首选机械瞄具可以看到参考录屏中的照门与准星。已保存的红点和三倍镜选择会继续生效，点装备面板里的「瞄具」即可切换。机械瞄具和红点随枪可用，三倍镜沿用解锁条件。按 **I** 检视两侧，右键可中断检视进入瞄准。

这套木护木、金属弧匣和徒手模型只替换玩家第一人称视图。枪表、命中、伤害、射速、世界模型与 NPC 保持原样。视图相机单独使用约 56.02° 的垂直视场角。切到 P17 或其他枪时由各自的视图配置恢复取景。启动前设置环境变量 `CQB_AK_V4=1` 可切回旧版，SCAR-L 仍用 V4。

| 动作 | 原始片段时长 | 游戏中的控制 |
| --- | --- | --- |
| 双侧检视 | 5.05 秒 | 左手释放护木、翻枪、托回、重新握持。中断时插值回到下一姿势 |
| 战术换弹 | 2.25 秒 | 左手带新匣上来，握住并取下带余弹的旧匣。新匣挂入、压实后，左手带旧匣退出画面，再回握护木 |
| 空仓换弹 | 2.70 秒 | 用新匣顶开空匣，空匣翻转落下。装入后绕到另一侧拉柄。已提交时切枪，下次可单独完成拉柄 |

导演从状态机读取进度。默认换弹时间随手感档位、配件和技能倍率变化。两种动作均由 `mag_hook` 触发一次库存结算。之前取消时倒放，之后取消时保留已装入的弹匣。抛壳由游戏发出，导入模型的演示弹壳在游戏里隐藏。手腕始终根据掌心局部坐标定位，避免独立动画轨道压缩后分离。

资源为 `assets/fps/ak/classic/ak47.gltf` 和同目录四个二进制缓冲区。更新时使用 `python tools/art/pack_fps_viewmodel.py input.glb assets/fps/ak/classic/ak47.gltf`，并在 Godot 4.7.2 导入。测试套件 `fps_ak47` 覆盖双侧检视、瞄具、30/60/120 Hz 换弹、打断、复位与库存。手腕关节、侧面反光和贴墙收枪的最终观感仍需在本机显卡上核对。

---

<a id="p17-g17-v2"></a>

## P17 第一人称 G17 V2

P17 默认加载 `assets/fps/pistol/g17_v2.gltf`。单独持有手枪和从主武器切到副武器共用 `fps_g17_view.gd`。存档、弹药、命中、声音和 NPC 外观沿用原系统。下文 V1 记录供旧版和模型实验室对照。

运行时资源包括同目录下的 `g17_v2.gltf` 与四个 `g17_v2_*.bin` 文件。原始 GLB 更新时运行 `python tools/art/pack_fps_viewmodel.py input.glb assets/fps/pistol/g17_v2.gltf`，再由 Godot 4.7.2 导入。该工具保留每段网格、贴图和动画的字节内容，导入后无需运行脚本。

| 操作或状态 | 画面和结算 |
|---|---|
| 拔枪、收枪、腰射、瞄准 | 动作由导演时钟采样。行走、冲刺、贴墙、近战和后坐继续走公共姿态管线。 |
| 射击、最后一发 | 只在 Weapon 确认后播放。空仓保持滑套后定，切枪再切回也保留。弹壳由 Weapon 生成一次。 |
| 战术换弹、空仓换弹 | 基准时钟 1.40 秒装入弹匣，空仓在 1.76 秒释放滑套。两者之间打断会先补完复位，再允许射击。 |
| 默认 I、Alt + I | I 完整检视，Alt + I 快速查膛。空仓自动采用挂机检查。检视不会换弹或改变库存。 |
| 互动、投掷 | 左手离枪执行动作。世界交互、投掷物数量与释放时点仍由原系统管理。 |
| 装备 | 红点使用 SQ02，倍镜与手电座沿用 GunKit。普通和快换弹匣用短底板，扩容用长底板。消音器独立控制外观、枪口焰和枪口位置。 |
| 靠墙 | 腰射贴近障碍时小幅收枪。带消音器时提前收回。举镜和冲刺时淡出该偏移，保留原有瞄准射线。 |
| 击发与操作声 | 每次确认射击播放一个合成样本。普通、消音各有末发版本，末发没有滑套前冲声。检视与换弹标记只触发相应接触声。 |

手枪本体和公共姿态管线分担后坐。操作手感设置控制额外的抬枪、回弹与贴墙收回幅度。视图层的余烟在出枪口时固定世界坐标并上浮，旧版三片烟雾在 G17 接管时关闭。查膛中途转瞄准时，滑套先复位，左手再回到握持位置。空仓检视一直保持挂机。

启动前设置 `CQB_PISTOL_V4=1` 可对照旧版。只想看参考视频的机械瞄具时设置 `CQB_PISTOL_OPTIC=none`，它只影响视图。退出并清除对应的环境变量即可恢复默认。

Godot 4.7.2 导入后，运行 `python tools/run_pistol_fps_checks.py --godot <Godot路径> --output <仓库外目录>`。其中 `tests/verify_fps_g17.gd` 使用实际 glTF 和导演，替身武器记录弹药提交与射击次数。真实 Player 与 WeaponManager 的切枪和动作时钟由 `tests/run_regression.py` 的 `fps_policy` 套件覆盖。实机复核应包括窄门贴墙、快速中断检视、连续切枪、不同配件下的瞄准遮挡与换弹手腕姿态。

---

<a id="weapon-pistol-v1"></a>

## WEAPON-PISTOL-V1（原 docs\WEAPON-PISTOL-V1.md）

# 手枪外观与滑套表现 V1

## 范围与状态

原创黑色聚合物服务手枪游戏外观。模型、分件、语义接口、滑套往复/空仓挂机的独立表现已制作。后续按用户要求，已接既有第一人称导演与 V4 双手动作首版，详见 `WEAPON-PISTOL-FPS-V1.md`；**生产代码已接线，但完整游戏、最终手指贴合和实机验收未完成**。接管时使用本 PR 手枪外观；不改弹药/弹道/伤害数据、地图、存档或默认入口。

分支 `feat/weapon-pistol-model-20261022`，Draft PR #58。实际起始父提交 `251ab161a22d90067a42e77ee4f45f38293beb73`；制作期间 main 前进到 `f97cc07af8884dd13e36e7654250d251531307de`，通过普通 merge 同步，合并提交 `03300f4e3160599f628d82190658a892e2a65ed1`。没有 force-push、合入其他 agent 功能分支或合并本 PR。

## 模型与分件

- 56 网格 / 10,292 三角形 / 5 个语义模块；4 个自包含 glTF：`core`、`slide`、`barrel`、`magazine`。
- `core` 保存枪身/握把、镂空护圈、扳机、控制件及全部语义树。滑套、枪管、弹匣由专属加载器挂到原节点，无静默补锚点。
- 5 个模块：枪身、滑套、外观枪管、弹匣、控制件。每个独立活动件以局部变换驱动，不写枪械整体姿态。
- 米制、Godot +X 右 / +Y 上 / -Z 枪口，根与 `WPN_Body` identity。原生源轴为 Blender +X 右 / +Y 枪口 / +Z 上。
- 仅有原创外部可见结构、PBR 微纹理、后部防滑槽、握把点纹、销钉和机械瞄具。没有功能性内部机械、制造图纸、品牌或铭文。
- 当前为完整外观候选而非最终写实精品：独立 UV/磨损/法线烘焙、LOD、材质合批和最终材质精修未完成。

## 锚点与附件

精确局部变换见 `assets/models/weapons/realism_v1/pistol/interface.json`，命名空间 `realism-pistol-v1`。

| 接口 | 所属 | 用途 |
| --- | --- | --- |
| WPN_Grip_R / WPN_Support_L | WPN_Body | 手枪双手接触参考；FPS 适配器已用于 V4 目标解算，最终皮肤贴合未验收 |
| WPN_Magwell / MagazineSeated / MagazineOut | WPN_Body | 可拆弹匣接口；Out 为美术展示位，不是已验收换弹路径 |
| WPN_MagazineGrip | WPN_Magazine | 副手抓匣参考 |
| WPN_Muzzle | WPN_Barrel | 枪口权威位置，随外观枪管运动 |
| WPN_EjectionPort | WPN_Slide | 随滑套；局部 +X 为抛壳方向 |
| WPN_ChargeHandle | WPN_Slide | 手拉滑套的接触参考，不是第二个活动件写入者 |
| WPN_OpticSocket | WPN_Slide | 共享附件 identity 安装，随滑套运动 |
| WPN_SightRear / WPN_SightFront | WPN_Slide | 机械瞄准线 |

无枪托、无可见选择杆，分别明确 `not_applicable`，不创建假节点。可见往复件使用 `WPN_Slide`；不伪造步枪枪机或 AK 拉机柄。

默认 `none`；兼容共享 `sq01_frameless` / `sq02_thinframe`。枪身只含低矮安装轨；没有把共享 AK 顶轨或一份瞄具模型复制入本枪目录。拒绝 `embedded`、未知 ID 和缺插槽请求；失败保留已有附件。光学脚本/几何/Shader 均原样复用目录。

## 活动件与接线契约

- `pistol_component_motion.gd` 只保存视觉状态，无弹量权威。
- `confirmed_shot(ammo_after)` **只能在 Weapon 确认打出一发后调用**；正常射击往复复位，末发到后位后保持挂机。没有定时自动解锁。
- 装入弹匣本身不会解锁；在真实换弹提交之后，由对应时间轴的滑套释放标记调用 `release_after_commit(ammo_now, true)`。空匣/未提交释放被拒绝。
- `sample_magazine(p)` 由调用方时间轴驱动，不另跑换弹结算计时器。
- 独立模型 lab 可用 `reset_from_weapon(ammo_now)` 复位。正式 FPS 适配器额外保存已提交未放套状态；切枪、死亡、取消不能仅因 ammo>0 就清除该锁，见后续 FPS 契约。
- `pistol_model_view.gd` 只写滑套/外观枪管/弹匣局部变换。枪身最终姿态仍留给既有 pose pipeline，不能与旧导演同时抢写节点。
- 独立 lab 有明确的 3 发 **演示弹量**，不代表生产 Weapon 已接入。`R` 仅演示提交后的释放，不是完整手部换弹动画。

## 观察与重建

入口 `scenes/labs/pistol_model_lab.tscn`，或 `start-pistol-model-lab.bat`。1/2 左右、3 顶部、4 三分之四、5 机械 ADS、6 红点 ADS；Space 演示射击，R 演示已提交换弹/释放，M 拆匣，C 取消复位，F1/F2/F3 切附件。

```sh
blender -b --factory-startup --python tools/art/build_realistic_pistol.py -- "$PWD" /data/weapon-qa/pistol-delivery
python tools/art/validate_realistic_pistol.py "$PWD"
python tests/test_pistol_static.py
godot --headless --audio-driver Dummy --path "$PWD" --editor --import --quit
godot --headless --audio-driver Dummy --path "$PWD" --script res://tests/verify_pistol_model.gd
# 必须有真实图形环境；输出放仓库外。
PISTOL_CAPTURE_DIR=/data/weapon-qa/pistol-frames godot --audio-driver Dummy --path "$PWD" --script res://tests/rec/pistol_shots.gd
```

生成器只保存 `*.generated.blend`，不覆盖手工源。原生源单独交付，未建立/验收二进制 Git LFS 链。原生二进制、工具、缓存、截图、参考图与用户存档不入源码仓库。

## 第一人称准备与下一门槛

已提供实际相机的机械瞄具和 SQ02 光学视角、68° FOV 候选、300mm 眼距候选、双手/弹匣锚点与活动件表现接口；投影测试覆盖 60/68/80° 与 16:9/4:3。这里只证明瞄准线投影不漂移，不证明手部接触、遮挡或完整 ADS 已通过。

上述为模型阶段准备。后续 FPS 阶段已制作专属 profile/空仓与战术时间轴、V4 双手和既有导演事件接线，并运行受影响基础/V4 套件；详见 `WEAPON-PISTOL-FPS-V1.md` 和 `qa/weapon-pistol-fps-v1/README.md`。真实库存/弹道仍需完整游戏联测，不能用替身测试替代。新枪加载必须零锚点 fallback。

专项结果、失败记录、工具来源与边界见 `docs/qa/weapon-pistol-v1/README.md`。Windows/RTX 4060、性能、完整游戏、第三人称/世界掉落均未验收。


---

<a id="weapon-shotgun-realism-v1"></a>

## WEAPON-SHOTGUN-REALISM-V1（原 docs\WEAPON-SHOTGUN-REALISM-V1.md）

# 写实泵动霰弹枪 V1

## 范围与定位

本资产是 `m870` 破门槽的原创外观候选，按用户提供的两张截图提取传统木质枪托、木质护木、泵动结构、长枪管与机匣顶轨的视觉方向。未复制品牌铭文、商标、第三方网格、第三方贴图、内部机械结构或制造尺寸；参考截图不进入仓库。

该轮完成游戏外观、模块拆分、语义接口、共享瞄具挂载、管式逐发装填 profile 与静态 QA。官方 Blender 4.5.3 LTS 已完成两段倒角、硬边法线、原创木纹/金属微表面与可编辑源文件；官方 Godot 4.7.2 已在隔离工程完成冷导入和专项测试。尚未完成手臂接触、实际动作接线、游戏内画面或目标 GPU 性能验收，因此状态仍是 **精细美术/第一人称适配候选**，不是生产可用资产。

## 文件

- 运行时资产：`assets/models/weapons/realism_v1/shotgun/`
- 可重建生成器：`tools/art/build_realistic_shotgun.py`
- Blender 精修/导出：`tools/art/finalize_realistic_shotgun.py`
- Blender 五视角渲染：`tools/art/render_realistic_shotgun.py`
- 静态验证器：`tools/art/validate_realistic_shotgun.py`
- 运行时装配：`scripts/weapons/labs/realistic_shotgun_asset.gd`
- 第一人称数据：`scripts/fps/shotgun/fps_shotgun_profile.gd`
- Godot 验证入口：`tests/verify_realistic_shotgun.tscn`
- QA：`docs/qa/weapon-shotgun/README.md`

## 模型与模块

| 模块 | 内容 | 网格 | 三角形 |
| --- | --- | ---: | ---: |
| `core.gltf` | 机匣、枪管、管式弹仓、扳机护圈、抛壳窗、装填口、顶轨 | 27 | 3,888 |
| `foreend.gltf` | 可动木质泵动护木及防滑槽 | 9 | 2,160 |
| `furniture.gltf` | 木质枪托、握持颈与橡胶托底 | 4 | 592 |
| `sights.gltf` | 前珠、前准星座、后缺口 | 6 | 708 |
| `shell.gltf` | 独立 12 号外观弹壳道具 | 3 | 648 |
| **合计** |  | **49** | **7,996** |

所有 glTF 使用内嵌 buffer 与内嵌原创 PBR 微表面贴图、米制、根缩放 1；运行时轴为 `+X` 右、`+Y` 上、`-Z` 枪口。Blender 4.5.3 LTS 收口脚本会焊接生成器的面边界、应用两段游戏倒角、按 48° 拆分硬边并重新导出；可编辑 `.blend` 作为 PR 外二进制交付，避免用文本 API 伪装 Git/LFS 版本管理。

## 接口

通用锚点：

- `WPN_Body`
- `WPN_Grip_R`
- `WPN_Support_L`
- `WPN_Muzzle`
- `WPN_EjectionPort`（局部 `+X` 抛壳）
- `WPN_OpticSocket`
- `WPN_StockContact`
- `WPN_SightRear`
- `WPN_SightFront`

霰弹枪专用锚点：

- `WPN_Pump`：泵动护木活动根
- `WPN_Bolt`：可见枪机活动根
- `WPN_ShellLoadPort`：机匣底部装填口
- `WPN_ShellInsert`：单发压入提交目标
- `WPN_ShellGrip_L`：副手拿弹参考

`WPN_Magazine`、`WPN_Magwell`、`WPN_MagazineSeated`、`WPN_MagazineOut`、`WPN_MagazineGrip` 明确为 `not_applicable`：本枪使用固定管式弹仓和逐发装填，不伪造 AK/AR 弹匣接口。

## 附件

枪身自带顶轨，并提供 `WPN_OpticSocket`。共享目录中的下列状态可用：

- `none`（默认）
- `sq01_frameless`
- `sq02_thinframe`

附件根以 identity 安装；没有复制瞄具资产，也没有在 FPS 代码中增加枪械专用 `OPTIC_OFFSET`。`embedded` 不列为兼容状态，因为本资产只带机械瞄具，没有内嵌光学瞄具。

## 第一人称准备

候选参数：

- FOV：72°
- 眼距：145 mm
- ADS 时间：0.19 s
- 容量：6 发
- 泵动总时长：0.42 s
- 泵动行程：105 mm（仅游戏外观动作量，不是制造尺寸）
- 装填：进入 0.28 s；每发 0.62 s；退出 0.36 s
- 每发提交标记：`shell_insert`
- 抛壳标记：`eject`

`fps_shotgun_profile.gd` 明确禁止套用 AK 弹匣时间轴。每发装填单独提交，取消时只保留已过 `shell_insert` 的弹药变化；泵动和抛壳使用 `WPN_Pump`、`WPN_Bolt`、`WPN_EjectionPort`。

本轮没有修改 `fps_director.gd`，避免在未完成手臂视图和 Godot 回归前引入第二个枪身写入者或破坏已经验收的 AK 接管路径。正式接入时应让导演按 `model_kind == "shotgun"` 选择专用视图/adapter，继续由现有姿态管线写最终枪身变换。

## 回退

资产为新增目录和新增装配入口，没有替换当前生产 M870。删除下列新增路径即可完整回退：

- `assets/models/weapons/realism_v1/shotgun/`
- `scripts/weapons/labs/realistic_shotgun_asset.gd`
- `scripts/fps/shotgun/`
- `tests/verify_realistic_shotgun.*`
- `tools/art/*realistic_shotgun.py`
- 本说明与对应 QA 文档

---

<a id="weapon-smg-realism-v1"></a>

## WEAPON-SMG-REALISM-V1（原 docs\WEAPON-SMG-REALISM-V1.md）

# 写实冲锋枪候选 V1

这是原创的紧凑型冲锋枪游戏外观候选，不是特定品牌或可制造复刻。视觉方向来自制作人提供的三张第三方游戏截图：固定聚合物枪托、短护木、冲压式上机匣、弧形可拆弹匣与开放顶导轨。截图、商标、红色铭文、第三方网格和贴图均未提交或复制。

## 范围

- 五个可重建模块：`core.gltf`、`foreend.gltf`、`furniture.gltf`、`magazine.gltf`、`optic.gltf`。
- 77 个网格，14,552 个三角形；米制、根缩放 1、Godot `+X` 右 / `+Y` 上 / `-Z` 枪口。
- Blender 4.5.3 LTS 生成器：`tools/art/build_realistic_smg.py`。运行时 glTF 使用内嵌缓冲区与内嵌原创微表面纹理；可编辑 `.generated.blend` 输出到仓库外的交付目录。
- `optic.gltf` 只含机械瞄具、顶导轨和 identity 安装基准，不复制 SQ01/SQ02 瞄具。

## 接口

权威数据是 `assets/models/weapons/realism_v1/smg/interface.json`（`realism-smg-v1`）。通用根与锚点：

- `WPN_Body`、`WPN_Grip_R`、`WPN_Muzzle`
- `WPN_Magazine`、`WPN_Magwell`、`WPN_MagazineSeated`、`WPN_MagazineOut`、`WPN_MagazineGrip`
- `WPN_EjectionPort`（局部 `+X` 抛壳）
- `WPN_OpticSocket`（兼容 `none`、`sq01_frameless`、`sq02_thinframe`）
- `WPN_ChargeHandle`、`WPN_StockContact`、`WPN_Support_L`
- `WPN_SightRear`、`WPN_SightFront`

不使用新 fallback。共享附件以 identity 挂到插槽；枪身导轨不会随附件重复实例化。

## 第一人称准备

`FpsWeaponProfile.smg()` 登记 72° 候选 FOV、120 mm 候选眼距、0.145 s ADS、800 RPM 节奏。战术换弹和空仓换弹均在 `mag_seat` 提交；空仓时间线额外包含 `charge_handle` 标记。`fps_smg_asset_adapter.gd` 只验证锚点和读取数据，不写枪身变换；最终姿态仍由现有 `FpsPosePipeline` 单一写入。

当前是**第一人称适配准备**，不是正式手臂/状态机生产接入。尚未把 SMG 交给 `FpsDirector`，也未完成 V4 手臂接触、动画构图、取消复位、SQ01/SQ02 实机 ADS、枪口/弹壳连续画面或正式 Weapon 数值接线。

## 重建

```sh
LD_LIBRARY_PATH=/path/to/local/gl-libs:/path/to/blender/lib \
blender -b --factory-startup --python tools/art/build_realistic_smg.py -- \
  "$PWD" /tmp/smg-delivery
python3 tools/art/validate_realistic_smg.py "$PWD" /tmp/smg-static-validation.json
```

参考图只保存在任务沙箱的 `weapon-reference` 目录，不进入仓库。


---

<a id="square-reflex-library-v1"></a>

## SQUARE-REFLEX-LIBRARY-V1（原 docs\SQUARE-REFLEX-LIBRARY-V1.md）

# 方形开放式红点素材库 V1

## 入库内容与范围

制作人接受裸露方形镜片与细边框两种方案，本次同时提供：

- **SQ01 Frameless**：裸露方窗，仅底部固定，无上沿／两侧金属框。
- **SQ02 ThinFrame**：相同镜片、低矮夹座和接口，增加细边保护框；没有圆筒或长遮光罩。
- **AK DustCover TopRail**：历史独立配合资产，供旧实验场景/对照使用；当前精修 AK 已自带贴合机匣的导轨，运行时不可再叠加第二条。

这是原创脚本建模的游戏附件素材，不是从其他游戏提取的资产，也不是品牌复刻。没有外部贴图依赖或第三方商标；材质使用可编辑 PBR 参数。未新增未知第三方素材许可。参考的开放式反射瞄具结构不等于可制造图纸或真实光学／抗冲击认证。

本分支从 PR #11 的 `b4f7020e0afa8b20b10e1fa5faa45646ef8fab89` 建立。**只新增素材、接口和独立预览／测试，原 AK、人物、第一人称动画、生产玩家、弹药、地图与默认启动场景均不修改。** 不合并 main 或其他人的制作分支。

## 文件位置

- 运行时：`assets/models/optics/square_reflex_v1/`；三件标准内嵌 buffer 的文本 glTF，无运行时下载。
- 两款 Godot 包装场景：`sq01_frameless.tscn`、`sq02_thinframe.tscn`。实例化包装场景才有动态红点；直接导入裸 glTF／GLB 只有实体、玻璃和透明 reticle surface，**不会把静态红点烙在模型上**。
- 光学脚本／shader：`scripts/optics/square_reflex_optic.gd`、`square_reflex.gdshader`。
- 预览入口：`scenes/labs/square_reflex_library_lab.tscn`，按 1／2 换款，F1 偏移眼位；不是射击或玩家移动场景。
- 可重建源码：`tools/art/build_square_reflex_library.py`、`finalize_square_reflex_library.py`；结构审计 `validate_square_reflex.py`。
- 可编辑真实 `.blend`、三件标准 `.glb`、独立小工程、预览和 QA 随完整 ZIP 在 Notion 素材库交付。**二进制没有通过文本 MCP 伪装提交，不能称 Git LFS／二进制版本管理已经完成。**

## 单位与接口

| 项目 | 值 |
| --- | --- |
| Godot 轴 | +X 右、+Y 上、-Z 前 |
| 单位／根缩放 | 米／1 |
| 镜片可见宽高 | 30 × 26 mm；圆角 1.5 mm |
| 玻璃厚度 | 0.8 mm |
| 瞄具原点 | 低夹座对应导轨顶面基准；根变换 identity |
| 镜片／光轴中心（瞄具局部） | `(0, 0.028, -0.00856)` m，取 reticle surface 平面 |
| 挂点 | `OPTIC_Mount`、`OPTIC_Aperture`；实际表面 `LensReticleSurface` |
| 低夹座 | 匹配本库 21.2 mm 轮廓顶导轨；带真实槽位对应的止退键 |
| 顶导轨 | 长 126 mm，12 齿，包含底部接触垫，`RAIL_ClampDatum=(0,0.0075,0)` |

Blender 原始轴是 +Z 上、+Y 前，由标准 glTF 导出器转换。原生 `.blend` 的三个 Collection 已标记为 Asset，带自定义预览和标签；展示使用分开的 Collection Instance，不改变源资产的 identity 根节点。将文件所在目录加入 Blender Asset Libraries，或从 `.blend` Append 对应 Collection；手改请另存为独立文件，不覆盖 generated 版本。

## 当前共享安装规则

当前运行时不再由 AK 适配器写两组专用偏移。武器在导轨顶面提供 `WPN_OpticSocket`，共享附件根以 identity 安装到该节点：

```gdscript
var socket := weapon.find_child("WPN_OpticSocket", true, false)
socket.add_child(optic)
optic.transform = Transform3D.IDENTITY
```

`ak_dustcover_toprail.gltf` 保留给旧预览和历史对照；精修 AK 的导轨已属于枪身，不能与它叠加。其他枪可以复用 SQ01/SQ02，但必须先按自身几何放置并验收同名插槽；共享不代表无条件兼容所有枪族。通用规则见 `WEAPON-ASSET-CONTRACT-V1.md`。

## 红点实现与眼距

- 镜片表面上的平行局部光轴求交近似；眼在前方或交点超出带圆角方窗时不显示。实体边框保留正常深度遮挡，不是屏幕 HUD 常驻点。
- 名义六 MOA 直径；采用 1.75px 半径的可读性下限，所以在小尺寸画面不是严格物理 MOA 大小。不是完整反射光学、视差或弹道归零仿真。
- 有两台相机的 FPS 项目必须显式把该实例的 `camera` 指向正确的武器视图相机；不可依赖自动取得的世界相机。
- 本库独立对照在相同 75° FOV 下测试 **254mm → 127mm**，验证素材在两个距离的显示。**没有将原 FPS 玩家／手臂动画改为新眼距**；后续仍要统一举镜目标、重烘焙动画、接触 IK 和近裁剪／枪托检查。

## 重建与验证

工具：官方 Blender 4.5.3 LTS (`67807e1800cc`)；Godot `4.7.2.stable.official.ed1daf0bf`。Blender 安装包 SHA256：`975c58fcb244273838534bba771e64ad87739216b0f9b39a888531a49a72d845`。

```sh
# DELIVERY is outside the repository; third argument is optional.
blender -b --factory-startup --python tools/art/build_square_reflex_library.py -- \
  "$PWD" /tmp/square-reflex-delivery "$PWD/assets/models/weapons/realism_v1/ak/core.gltf"
blender -b --factory-startup --python tools/art/finalize_square_reflex_library.py -- \
  /tmp/square-reflex-delivery /tmp/square-reflex-qa
python tools/art/validate_square_reflex.py "$PWD" /tmp/optic-structure.json
# Use a clean isolated project for scoped cold validation; do not claim full-game results.
godot --headless --audio-driver Dummy --path /path/to/isolated/project --editor --import --quit
godot --headless --audio-driver Dummy --path /path/to/isolated/project --script res://tests/verify_square_reflex.gd
# Actual graphics, not --headless (a valid display/software GL is required).
OPTIC_CAPTURE_DIR=/tmp/optic-frames godot --audio-driver Dummy --path /path/to/isolated/project \
  res://scenes/labs/square_reflex_library_lab.tscn
```

首次导入曾暴露第二款 Blender 重名后缀导致挂点找不到，已统一导出节点名；首次预览过曝已调整灯光。全画面红像素审计把甲板上的实体红色发射器滤片误当瞄准点，已改为完整投影镜片区域的审计，保留原失败。结构审计发现按钮标记与电池盖极小倒角产生退化三角形，已限制倒角相对零件厚度，重新导出并验证。失败资料单独保留，不当作通过证据。

通过项以 `docs/qa/square-reflex-v1/` 最终报告为准。这里只验收独立模型、接口、代表光学状态和代表图形；未验收动画接入、全视角透明排序、所有 GPU／Windows、最终 LOD／draw-call 优化、完整机件行程、所有人物姿势或全游戏回归。

