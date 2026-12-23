# 人物 V2：蒙皮与原生肢体 IK 编辑源

## 当前状态校正（2026-10-21）

- GitHub 实际状态：PR [#36](https://github.com/JadeeJacson/cqb-villa-breach/pull/36) 与 [#37](https://github.com/JadeeJacson/cqb-villa-breach/pull/37) 已分别于北京时间 2026-10-21 09:59:23 / 09:59:51 合并到 `main`。本文下方的 Draft／未合并表述是当时的历史状态，不代表当前分支状态。
- **代码合并不等于验收全部通过**。最后交付记录仍有综合 `verify` 804 项 / 3 失败（举枪胸口伤害、IR-40 迫降事件、普通 AR 实弹对照）；不能把普通 AR 同样零伤害当作 IR-40 成功。原始失败和未复现的逮捕超时均保留，不在文档更新中宣布修复。
- 角色专项 12/12 套、853 项及家具别墅 11/11 套、626 项是该次冻结源码的历史实测，不是本次重跑或最新主线全绿证明。
- 现行入口：[人物当前状态](../../../docs/CHARACTER-STATUS.md#character-current-status-2026-10-21)。历史记录仅用于追溯。

**以下为原研究/材质切片记录；原V2观察场保留，但正式游戏已在后续工作中接入V2衍生的原生蒙皮角色。不要将当时“生产未改”解释为当前游戏仍只有方块人。**

## 以下为历史交付记录（保留原始失败及当时状态）

这是独立角色样板，不是已替换主游戏的最终角色。164个变形骨、9段烘焙动作；人体来自MPFB的CC0数据，服装加工、装备、四张基础纹理和本轮动作由项目制作，没有复制旧HumanoidRig姿态表。

## 固定输入与生成

- Blender **4.5.4 LTS**、Godot **4.7.2**、Python3。
- 安装并启用官方MPFB **2.0.18**扩展`bl_ext.user_default.mpfb`。源码固定commit：`d0a32e57a7f915cb2f2b95410e2117648c7bbb7e`。
- 插件代码GPLv3与人体/骨架/权重/宏观target数据CC0分开处理。声明见[MPFB-LICENSE](MPFB-LICENSE.md)，资产许可全文见[LICENSE.ASSETS](LICENSE.ASSETS.md)；本库不分发插件代码。
- 固定成人男性宏参数和默认族群混合，不将上游基础人体称为项目完全原创。四张项目PNG纹理从提交的标准glTF无损恢复。

仓库根目录执行（将`blender`替换为实际4.5.4路径）：

```sh
python art_sources/characters/v2/tools/extract_textures.py
blender --background --python-exit-code 1 --python art_sources/characters/v2/tools/create_foundation.py
blender --background --python-exit-code 1 --python art_sources/characters/v2/tools/build_character.py
blender --background --python-exit-code 1 --python art_sources/characters/v2/tools/add_authoring_rig.py
blender --background --python-exit-code 1 --python art_sources/characters/v2/tools/test_authoring_roundtrip.py
```

依次检查`FOUNDATION_CREATED`、`CHARACTER_V2_BUILD_DONE`、`AUTHORING_RIG_DONE checks=33 failures=0`、`AUTHORING_ROUNDTRIP_DONE checks=14 failures=0`，以及退出码、traceback与覆盖数，不只看末行通过。固定扩展重新安装后，以上完整链已在空源目录实际重建。

生成文件相对本目录：

| 文件 | 用途 |
| --- | --- |
| `source/foundation.generated.blend` | 固定参数CC0人体与原始权重 |
| `source/buddy_v2.generated.blend` | 164变形骨、九段烘焙动作的导出源 |
| `source/buddy_v2.authoring.generated.blend` | 真正原生约束的肢体IK编辑源，纹理已打包 |
| `runtime/buddy_v2.glb` | 标准文本glTF包装的中间文件 |

生成器只写`.generated.blend`。**手工精修另存不含`.generated`的新名**，避免再次生成覆盖。二进制手工源的Git LFS提交/拉取链未完成；本库交付可重建脚本与文本运行时，不把本机二进制源冒充已入仓版本策略。玩家运行不需要Blender/Python。

## 编辑原生源

打开`buddy_v2.authoring.generated.blend`，Pose Mode用G/R操作手/足IK目标及肘/膝pole，共八个实际控制器。四条原生两骨IK、Copy Transforms、驱动和控件保存在文件内，不依赖Python callback。

- 骨架自定义属性`Limb_IK=1`启用IK；`0`恢复原FK/烘焙动作。164个变形骨的rest和蒙皮未被重写，24个机制骨不导出运行时。
- 默认只显示IK控件；按需显示骨集合02的解剖FK/手指，集合03机制默认隐藏。
- **目标只初始化到ready第一帧**。播放其他原烘焙动作前关闭IK；在其他姿态开始编辑前需重新对齐目标。没有自动FK/IK匹配、完整面部控制或游戏内IK适配器。
- 移动控件不等于新动作已进入Godot；制作后必须烘焙到变形骨、导出和重新验收。

## 几何、逐图、导入

```sh
blender --background --python-exit-code 1 --python art_sources/characters/v2/tools/test_weapon_clearance.py -- --report art_sources/characters/v2/diagnostics/hold.json
blender --background --python-exit-code 1 --python art_sources/characters/v2/tools/render_character.py
python art_sources/characters/v2/tools/package_gltf.py art_sources/characters/v2/runtime/buddy_v2.glb assets/characters/v2
```

448个整数/半帧样本检查真实变形枪托与衣服/装备三角形、临时封口衣服体积的包含性、双手相对参考与防反折。诊断封口不写入导出服装；开放袖口最近法线符号不是内外判据。95°是研究门槛，不是医学/人体工学标准。数值检查不能替代14源视图逐图目检与Godot实际导入。

包装后也要将生成的`runtime/character_definition.json`、`build_summary.json`更新到`assets/characters/v2/`。每份模块是标准自包含UTF-8 glTF2.0（buffer/PNG为data URI），不是GLB改后缀。11份模块共同保留关节顺序/rest/inverse bind，仅主资源携带动作；包装器转接到唯一Skeleton3D和AnimationPlayer，销毁重复骨架。缺模块/动作或骨架不兼容必须失败，不能回退旧方块人。

## 运行与门禁

Windows运行`start-character-v2-lab.bat`，可用环境变量`GODOT_EXE`指定引擎；或：

```sh
godot --path . res://scenes/labs/character_v2_lab.tscn
python art_sources/characters/v2/tools/accept_character_v2.py --godot /path/to/godot --project . --evidence /path/to/qa --negative-fixtures
```

要求至少59项正例、零失败/引擎错误，另验证缺模块、缺动作、错误inverse bind三个负例。生成目录、PNG提取与导入缓存不入Git；`.uid`保留。完整范围、失败和未验收项目见[阶段说明](../../../docs/CHARACTER-V2-STUDY.md)。


## 2026-10-15：人物 V2 动画制作基础小片（PR #4）

按制作人最新指示停止细抠贴肩/瞄具；PR #2 关闭保留，不把失败候选并入稳定样板。继续全身/手臂/十指/腕踝原生控件、真实衣裤/手套/鞋前掌绑定，以及三段控件烘焙练习。164 变形骨不扩容；新增 164 FK、30 手指机制、2 踝控件，原 4 链 IK 保留。独立 `start-character-v2-authoring-lab.bat`，不替换生产 Enemy/Buddy/Hitboxes，不修改地图/枪械/任务规则。

本轮另开全身源 211/0，三段147姿态烘焙（最大矩阵误差1.73e-6，末端接缝3.11mm），新练习干净 Godot 33/0及三类反例，原入口原资产重新59/0及三类反例，当前源持枪448/0；原生构建33/0和手套/鞋面重开14/0均本轮执行。七张实际图已逐张看过；脚踝练习穿地可见，**不算脚接触通过**。袖/领/裤脚仍是样板美术；不算完整换弹、状态转换、事件或最终角色完成。

原 `assets/characters/v2` 不动，新权重练习在 `v2_authoring_probes`。真实贴肩/瞄具继续未验收，不再阻塞本片。整栋别墅/入口/任务行为优先级、已有起居翼和并行服务翼 PR #3 历史均保留。主游戏 verify/ops/UI/Buddy 全量、Windows4060/音频、完整 LFS 二进制链未验收；Checks读取403不称CI成功。下一人物小片是可验证道具接触的换弹制作与事件时间轴、脚接触/转换，另行验收。

细节、失败/警告、逐图记录及重建方式见 `docs/qa/character-v2-animation-authoring/README.md`（从制作目录回到仓库根路径）。

### 全身动作制作层重建（本片新增）

沿用上方固定 Blender/MPFB 安装、foundation、texture、build 命令及固定上游提交，随后执行：

```bash
"$BLENDER" -b --python art_sources/characters/v2/tools/add_authoring_rig.py
"$BLENDER" -b --python art_sources/characters/v2/tools/add_animation_authoring.py
"$BLENDER" -b --python art_sources/characters/v2/tools/test_animation_authoring.py
"$BLENDER" -b --python art_sources/characters/v2/tools/bake_authoring_probes.py
python art_sources/characters/v2/tools/package_gltf.py art_sources/characters/v2/runtime/authoring_probes.glb assets/characters/v2_authoring_probes
python art_sources/characters/v2/tools/accept_animation_authoring.py --godot "$GODOT" --project . --evidence /path/to/authoring-qa
```

Blender 脚本失败时部分进程可能仍 exit 0，必须核对终止标记和 JSON failures，不能只看 shell 返回值。生成前保留 `art_sources/.gdignore`，避免 Godot 导入制作文件。新增源为 `buddy_v2.animation-authoring.generated.blend`，练习烘焙另存 `authoring_probes.generated.blend`；手工精修必须另存不带 generated 的新名字。

编辑：Body_FK=1 启用全身FK，Limb_IK=1覆盖手脚；腕FK属性 Curl_1..5/Splay_1..5 是相对快照的附加偏移，0保留原姿态。足IK的 Ankle_pitch/Ankle_bank 是角度，不是 heel/toe roll 或自动接地。集合04/05/06分别为全身、指链、足趾；MCH不直接动画。播放原烘焙动作必须将两个开关都设0。新 `.blend` 是可重建制作源，不入仓库二进制LFS链；运行时只导出原164变形骨。

本片有意保留既有 `assets/characters/v2` 资产；新鞋权重仅交付于新练习集，不要用重建的 `buddy_v2.glb` 默默覆盖原九段资产。重建未来发布时必须另跑原入口测试和逐图审查。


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

## 面部材质与构图预览

在 `scenes/labs/character_v2_lab.tscn` 按 **F** 或点右上角 **Frame face [F]**，镜头会跟随当前姿态的脸部；再次切换恢复先前的全身机位，不会换动作或改变暂停状态。可用无武装的 `finger_articulation` 对照眉毛和虹膜。见[操作与实测图](../../../docs/qa/portrait-framing.md)。
