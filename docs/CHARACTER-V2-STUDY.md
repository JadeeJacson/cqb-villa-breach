# 人物 V2：独立蒙皮、持枪与原生 IK 样板

## 当前状态校正（2026-10-21）

- GitHub 实际状态：PR [#36](https://github.com/JadeeJacson/cqb-villa-breach/pull/36) 与 [#37](https://github.com/JadeeJacson/cqb-villa-breach/pull/37) 已分别于北京时间 2026-10-21 09:59:23 / 09:59:51 合并到 `main`。本文下方的 Draft／未合并表述是当时的历史状态，不代表当前分支状态。
- **代码合并不等于验收全部通过**。最后交付记录仍有综合 `verify` 804 项 / 3 失败（举枪胸口伤害、IR-40 迫降事件、普通 AR 实弹对照）；不能把普通 AR 同样零伤害当作 IR-40 成功。原始失败和未复现的逮捕超时均保留，不在文档更新中宣布修复。
- 角色专项 12/12 套、853 项及家具别墅 11/11 套、626 项是该次冻结源码的历史实测，不是本次重跑或最新主线全绿证明。
- 现行入口：[人物当前状态](CHARACTER-CURRENT-STATUS-2026-10-21.md)。历史记录仅用于追溯。

**以下为原研究/材质切片记录；原V2观察场保留，但正式游戏已在后续工作中接入V2衍生的原生蒙皮角色。不要将当时“生产未改”解释为当前游戏仍只有方块人。**

## 以下为历史交付记录（保留原始失败及当时状态）

## 结果与观察入口

这是可运行、可重建编辑源的研究支线，不是最终美术或生产角色替换。生产Enemy/Buddy/Hitboxes、地图、枪械、主入口与`project.godot`不变；并行起居翼工作保留。

运行`start-character-v2-lab.bat`或`godot --path . res://scenes/labs/character_v2_lab.tscn`。拖动旋转、滚轮缩放、Space暂停、B骨骼、1–9状态。无武器状态隐藏训练枪，手铐仅在cuffed出现。制作与原生G/R控制说明见[编辑源README](../art_sources/characters/v2/README.md)。

## 本片具体改动

- **真实蒙皮与状态**：164变形骨、9烘焙clip、55,192源三角形；11标准glTF模块导入后归并为一个Skeleton3D，不用旧程序节点人回退。
- **持枪**：训练枪前移5cm，右掌按中指MCP接触反算、枪托收窄、上身世界yaw与头颈反扭分离；双手沿同一武器参考变换。低准备12°下俯并微前移，不再后拉穿入电台/肩带。训练食指伸直在护圈外。
- **变形**：领口使用附近颈/胸实际权重；鞋身与7环柔性靴筒分离，避免跪姿高靴筒倒翻成大环口。
- **真正编辑Rig**：4条原生两骨IK、8目标/pole、24不导出机制骨，`Limb_IK`切换；不是只有命名句柄。保存后另开进程验证真实手套和靴子蒙皮跟随。

九段clip：ready_idle、aim_idle、walk_ready、crouch_ready、crouch_walk、kneel_hands_up、cuffed_idle、look_scan、finger_articulation。独立clip不等于完整交互/转换库。

## 实际验收

最终源448个整数/半帧持枪样本零失败，原生约束33/0，另开Blender真实蒙皮跟随14/0，Godot4.7.2干净独立项目59/0、三类负例正确拒绝。最终远端检查点补验：当前交付及全新源重建的运行时输入各自通过59/0与三类反例；21张源/运行时/原生控件图已逐张记录。全新重建不保证全部资产逐字节相同；六组图形仍保留V-Sync警告，音频未验收。源与运行时逐图观察、原始日志、指纹、重建与失败分类见[QA记录](qa/character-v2-study/README.md)。基线失败和首次空目录打包缺少parts目录的问题保留，不以旧绿灯替代最终源。

## 边界与下一步

- 衣服、皮肤、装备与训练枪仍为简化工程美术；肩颈接缝精修、精确贴肩与眼睛—瞄具对齐未定版，不称精品/AAA完成。
- 原生IK目标仅初始化ready第一帧；其他动作先关IK，其他姿态编辑需重对齐。没有自动FK/IK匹配或完整面部Rig。
- 跨clip过渡、root motion/脚滑、事件/换弹/门交互、命中区、布娃娃、LOD、夜视/身份识别与生产整合未验收。
- 本轮主游戏verify、ops、UI、Buddy全量回归**未运行**；不挪用旧阶段计数。图形为Linux llvmpipe Compatibility，V-Sync驱动警告保留，不能推断Windows/RTX4060表现。
- 二进制手工源Git LFS提交/拉取未完成；生成器只写`.generated.blend`，手改另存。附件原生源可直接编辑，但不等于本库二进制版本链已完成。

下一步先通过实际贴肩/瞄具，再制作ready↔aim、站↔蹲、举手↔跪下转换和脚部接触/游戏事件测试，之后才考虑替换生产角色。地图/整栋别墅与任务行为优先级不变。

人体基础是MPFB2 v2.0.18 CC0数据，不称完全原创；项目服装加工/装备/纹理/动作与上游归属分开。[第三方声明](../THIRD_PARTY_NOTICES.md)。发布采用先远端PR检查点、再普通merge到main，不推本地合成历史、不强推；主入口不引用本支线，普通revert即可回退新增成果。


## 2026-10-15：人物 V2 动画制作基础小片（PR #4）

按制作人最新指示停止细抠贴肩/瞄具；PR #2 关闭保留，不把失败候选并入稳定样板。继续全身/手臂/十指/腕踝原生控件、真实衣裤/手套/鞋前掌绑定，以及三段控件烘焙练习。164 变形骨不扩容；新增 164 FK、30 手指机制、2 踝控件，原 4 链 IK 保留。独立 `start-character-v2-authoring-lab.bat`，不替换生产 Enemy/Buddy/Hitboxes，不修改地图/枪械/任务规则。

本轮另开全身源 211/0，三段147姿态烘焙（最大矩阵误差1.73e-6，末端接缝3.11mm），新练习干净 Godot 33/0及三类反例，原入口原资产重新59/0及三类反例，当前源持枪448/0；原生构建33/0和手套/鞋面重开14/0均本轮执行。七张实际图已逐张看过；脚踝练习穿地可见，**不算脚接触通过**。袖/领/裤脚仍是样板美术；不算完整换弹、状态转换、事件或最终角色完成。

原 `assets/characters/v2` 不动，新权重练习在 `v2_authoring_probes`。真实贴肩/瞄具继续未验收，不再阻塞本片。整栋别墅/入口/任务行为优先级、已有起居翼和并行服务翼 PR #3 历史均保留。主游戏 verify/ops/UI/Buddy 全量、Windows4060/音频、完整 LFS 二进制链未验收；Checks读取403不称CI成功。下一人物小片是可验证道具接触的换弹制作与事件时间轴、脚接触/转换，另行验收。

细节、失败/警告、逐图记录及重建方式见 `docs/qa/character-v2-animation-authoring/README.md`（从制作目录回到仓库根路径）。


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
- 角色侧影响：仅第一人称手臂在既有骨架上加局部旋转 delta 与前臂扭转分配，未改骨架与蒙皮权重。


## 2026-10-15：站定脚接触小片（PR #6）

在远端 main b4889297e2d3ecf9ac008feb6901c4999ddc9f1f 上新增独立 standing_weight_shift：4秒、97个控件/变形骨关键姿态，骨盆左右各25mm、轻屈膝下沉45mm，双脚支撑保持；原 v2、v2_authoring_probes 资产与入口不改，生产 Enemy/Buddy/Hitboxes、地图、枪械、规则不改。164骨顺序/层级/rest/inverse-bind 与原交付精确一致。原生制作源308个驱动与四链IK保留；只另存 foot_contact.authoring.generated.blend 和 foot_contact.generated.blend，不声称完整LFS二进制源链。

本轮实测：旧练习97姿态鞋顶点基线穿地58.12mm/支撑漂移42.24mm，保留失败；新源193姿态接触门禁通过，另开原生源8/0；干净Godot1111/0及缺模块/缺动作/错inverse-bind反例拒绝；另跑60Hz两循环481姿态2263/0，支撑最大漂移1.80mm、最大离地1.03mm、无穿地、循环骨骼位置误差0。Godot导入插值误差比Blender源大，仍在实现前冻结的2mm支撑漂移/离地门槛内，不扩大门槛。

12张实际关键帧＋1张背景诊断＋8张连续播放时间序列联系表已逐张检查并记录；全身/脚近景各录制481帧两循环（60Hz离线时间推进），目检使用15Hz抽帧联系表，不宣称人类实时窗口观看或软件渲染达到60FPS。录像以标准自包含HTML嵌入压缩MP4入仓，完整PNG帧仅本地保留、逐帧SHA索引入仓。图形为Linux llvmpipe Compatibility、Dummy音频，每次V-Sync警告保留。

观察入口 start-character-v2-foot-contact-lab.bat，或 scenes/labs/character_v2_foot_contact_lab.tscn；详细门槛、命令、失败与证据见 docs/qa/character-v2-foot-contact/README.md。本片仅站定重心/轻屈膝支撑，非通用接地、heel/toe roll、步态或站蹲转换；鞋服接缝仍粗糙，未作最终美术验收。站↔蹲、举手↔跪下依次另做一组可验收转换，枪械接口稳定后再做真正换弹；并行枪械PR #5已出现，不接管/重做模型。整栋别墅、入口、任务行为与服务翼PR #3优先级和历史保留。

主游戏verify/ops/UI/Buddy全量、Windows4060、真实音频、真实瞄准、事件/换弹、命中区/布娃娃/LOD/生产整合未验收；旧原入口本轮没有重新跑59项，不借用旧计数。GitHub Checks读取本轮403，不能称平台CI通过；仍仅正常merge，不绕保护。


## 2026-10-15：人物站立↔蹲下独立转换（PR #8）

从 main eb34bcca 出发，先冻结门槛/基线再制作 stand_to_crouch、crouch_to_stand 各2秒；骨盆下移28cm/后移12cm、低点两膝约90.8度，双脚支撑。164变形骨rest/inverse-bind不变，308驱动/四链原生IK保留；双手随上体路径，不接武器、不替换生产Enemy/Buddy/Hitboxes或游戏规则。

环境切换丢失未提交缓存后，从真实PR #8完整文本补丁和既有原生源缓存恢复；重建九模块SHA-256均与远端b5a1ce41精确一致，加载器Git blob亦一致。不是空源目录重建或完整Git克隆，未推本地合成历史。恢复后重新执行原生/烘焙门禁18/0、干净Godot4846/0及缺模块/缺clip/错inverse-bind反例拒绝；真实自动回调双循环3/0。Godot实际1008鞋顶点/20支撑顶点×481姿态：最深无穿地、最大支撑漂移0.646mm/离地0.825mm，骨盆降28cm，端点位置误差0、近衔接最大骨点移动0.319mm/1/60秒。原始2mm接触门槛未放宽。

11张实际关键帧与8张时间序列联系表逐张复核；全身/脚各481帧真实渲染双循环，录像HTML及逐帧SHA入仓。目检为15Hz抽帧联系表，不冒称人类实时窗口观看或软件渲染60FPS。图形为Linux llvmpipe Compatibility、Dummy音频，V-Sync警告与恢复依赖失败均保留。

入口start-character-v2-stand-crouch-lab.bat；门槛、命令、失败和证据见docs/qa/character-v2-stand-crouch/README.md。鞋服袖领裤脚仍粗糙，非最终美术/通用接地/生产状态机。举手↔跪下与真正换弹尚未制作验收；不接管并行服务翼#3或枪械模型，保留PR #5及原起居翼历史，整栋别墅/入口/任务行为优先级不变。

主游戏verify/ops/UI/Buddy全量、Windows4060、真实音频、瞄准/换弹/游戏事件、命中区/布娃娃/LOD/生产整合与完整二进制LFS链未验收。GitHub Checks本轮403、commit status为零结果pending，不称平台CI成功、不绕保护，仅普通merge。人体CC0与插件代码许可沿用既有分离声明。
