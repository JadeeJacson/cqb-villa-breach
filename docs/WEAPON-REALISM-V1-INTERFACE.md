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

已实现独立 V2 持 AK、低准备/抬枪、两骨接触 IK、旧匣摇出/收纳/新匣挂入摇锁、父节点归属、一次性库存 demo 和拆匣前取消。程序化动作，不是新 Blender clip 或生产接入。详见 [人物×AK说明](CHARACTER-AK-INTEGRATION.md) 与 [QA日志](qa/character-ak-integration/README.md)。

冷启动独立验收4521/0；实际722姿态的枪体网格顶点穿透候选0，故意穿透负例15条且exit1；6张实际Godot截图已查看归档。未验收完整表面接触/ADS/站蹲移动混合/生产射击弹药/Windows/全游戏；手指包握、肩颈蒙皮和弹袋位置有可见问题，故保持Draft。此条不改别墅优先级，不把旧历史状态覆盖成当前游戏进度。


## 2026-10-15 追加：第一人称 AK 红点阶段一（Draft PR #11）

制作人已同意先制作第一人称红点瞄准，并要求阶段性PR与GIF。`feat/fps-ak-reddot-stage1`从PR#10分出，stacked base为PR#10，仍间接依赖PR#7；未合并main、未修改别墅或生产玩家/弹药。

独立第一人称袖子/手套、Blender脚本烘焙0.4秒举放镜、新增红点附件与实际镜片shader已实现。冷启动80977逐采样断言/0失败；真实240帧录制、143帧红点像素检查通过，GIF由同一实际帧生成。大部分断言是逐骨位移/缩放，不代表80977种功能；脚本烘焙不等于人工精修动画。首轮关键帧/红点/纹理导入失败保留。

详见 [FPS-AK-STAGE1](FPS-AK-STAGE1.md) 和 [QA证据](qa/fps-ak-stage1/README.md)。手指/手腕及镜架仍需精修；第一人称换弹、开火/弹药、正式玩家接入、走跑蹲/碰墙、Windows与全游戏回归未完成，整体保持Draft。GIF在Notion进度页交付。此条不改变别墅并行制作分工。


## 2026-10-15 追加：方窗红点直装与127mm近眼ADS（阶段二 / Draft）

`feat/fps-square-reflex-integration-20261015`以素材PR#12的617d0a7为基线，间接依赖#11/#10/#7；门槛先提交c5705c3。两款方窗已接入原独立FPS lab，默认SQ02细边框、1/2切换SQ01/SQ02；取消旧侧架/立柱/悬臂，防尘盖顶轨低夹座直装。实际镜片眼距254→127mm，两相机75°FOV不变；原FPS几何派生重烘焙0.4秒/60Hz可编辑举镜，原人物/AK资源不改。

本轮官方Godot4.7.2新目录冷导入0error/0warning、81127逐骨/接触检查和1915方窗/距离/运动/近裁剪检查均0失败；两手挂点≤0.2363mm，IK前回导≤0.8639mm，60Hz最大关节单步30.414mm≤35mm。多数是逐骨采样，不是83042种功能。真实360帧/12秒中200个明确光学状态像素通过；首轮14帧纵向UV符号失败完整保留，修shader后同门槛重录。150mm错距离代码负例正确exit1。

GIF20fps/240帧与MP4原30fps/360帧均由同一真实帧序列生成，原生手臂源另开验证；同世界视角75°FOV新旧对照随Notion进度页交付。Linux llvmpipe、补光/Dummy音频、确定性采样，各录制VSync warning保留，不是实时性能或Windows4060/完整游戏通过。

手套袖口/手指/手腕仍粗糙，第一人称换弹/开火/弹药/生产接入/行走蹲/碰墙/目标GPU与主游戏全量未验收；继续Draft、不合并main，不动别墅并行分工。阶段说明[FPS-SQUARE-REFLEX-STAGE2](FPS-SQUARE-REFLEX-STAGE2.md)，实证[QA](qa/fps-square-reflex/README.md)。历史记录仅追加，二进制.blend通过原生附件交付，不冒称Git LFS链已完成。


## 2026-10-16 追加：第一人称手部精修 + AK 战术换弹（阶段三 Draft checkpoint）

- 独立实验室成果，**非正式游戏整合**；分支 `feat/fps-hands-reload-20261015`，Draft PR #15（base 为 PR #14 分支，不合并 main）。生产 Player／弹药／Enemy／Buddy／Hitboxes 未改，骨架／rest／骨长／缩放／武器接口未改。
- 结果：verify 4172/0；冷隔离验收通过且早 seat 变异体按预期失败；阶段二 81127/1915 原样通过、150mm 负例失败；手部 H1/H2/H4/H5 通过，**H3 ADS 袖口未达标（右0.568／左0.679，门槛0.70）**；真实 Godot 连续录制 330 帧审计通过（llvmpipe 软件渲染，唯一 warning 为 V-Sync）。
- 换弹为 GDScript 标定时间轴 + IK，不是 Blender 烘焙；未借用旧第三人称换弹。详见 `docs/FPS-HANDS-RELOAD-STAGE3.md` 与 `docs/qa/fps-hands-reload/`。
- 武器接口影响：弹匣在换弹时换父节点（保持世界姿态），读取既有接口挂点，未改 `interface.json`。
