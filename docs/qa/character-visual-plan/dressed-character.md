# D · 着衣人物资产品质迭代

2026-12-27 08:37 UTC−6 用户要求持续推进，质量优先，素材不合适可以自己用 Blender 制作。C阶段的无纹理手臂、标准人形不作为正式写实素材。本阶段只做普通着衣人形的独立艺术资产、普通姿势/动画、材质及资源品质验证，不改正式角色、控制、武器或玩法。

## D1 · 真实着衣人形和两轮美术选择

比较 Quaternius（原 CC0 动作基线仍好用，但样式是风格化人形）、[MPFB 官方 Blender 扩展](https://extensions.blender.org/add-ons/mpfb/) 及 [MakeHuman 核心资源许可](https://static.makehumancommunity.org/about/license.html)，采用 MPFB 2.0.18 固定 [提交 d0a32e5](https://github.com/makehumancommunity/mpfb2/tree/d0a32e57a7f915cb2f2b95410e2117648c7bbb7e)，程序 GPL-3.0+ 独立安装运行，不将程序打包进游戏；[核心资产CC0](https://github.com/makehumancommunity/mpfb2/blob/d0a32e57a7f915cb2f2b95410e2117648c7bbb7e/LICENSE.md)。通过 [官方 system assets](https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html) 的 manifest 核对具体 10 个选择（young_asian_male、low-poly、brown、eyebrow004、eyelashes01、short01、male_casualsuit01、shoes02、teeth_base、tongue01 均 CC0），只提取所需 47 份文件及许可来源，归属为 makehuman_system。两个原始下载包 SHA256 固定在脚本，模型开发不依赖不明来历资产。

- 真正生成两版完整成年着衣人物（皮肤、面部、眼睛/眉毛/睫毛、头发、衣着、鞋）。初版 short03 + casualsuit03 + shoes03：面部被长刘海遮住一半、条纹衬衫有高频细节，虽优于白模仍不选用。审阅实际原始服装/发型缩略图，改为 short01、casualsuit01、shoes02；适度年龄与身体比例参数，日常普通服装，非真人特定肖像。
- 第二版从原始 CC0 数据实际构建 Blender 4.3.2 可编辑 .blend 与 game-engine GLB，53骨、9个加权网格、10张嵌入纹理、47,214源三角形。导出器初始把全部材质设为透明混合；逐张核对原 diffuse（RGB或 alpha 全255），仅衣服、鞋、身体、舌 4个确实不透明材质改为 OPAQUE，保留有透明纹理或需进一步审查的5个材质原设置。几何/骨架/原纹理二进制不改。
- 当前优选实际 `human-opaque.glb` 21,153,044 B、SHA256 f50dfbb10ba24cd7141943c3e71f3b1a7c58cd184a42c8c22b2271054abf3972。初版源24,932,672 B；因不同资产，不把差值归因于性能优化。导出器明确报告缺 Draco 库、纹理 sampler 合并提示和>4 joint influence归一化；生成可正常读的普通未压缩 glTF，尚未证明动画变形无损。
- 用实际导出的第二版资产重新导入 Blender，普通 A-pose略放松双臂作为艺术快照，Cycles CPU40 samples，640×800全身/640×640近脸。目视：实际脸、手、织物、头发、衣领褶皱明显改善；仍有腿下部浅色斑点（需区分UV材质与穿模）、鞋面过亮、手指姿态和近脸发束质感待进一步打磨。不是最终写实角色、不是 Godot 原生画面。任何动画、真实GPU、生产角色适配仍待验证。
- 原生 Godot 4.7.2 ed1daf0bf 独立项目真实 GLB 导入，39/39合同、零引擎 ERROR/WARNING；实际53骨、9个有skin的mesh、9个有贴图材质、4不透明、47,214三角形及三个固定观测机位通过。没有游戏控制/物理体、没有正式角色替换。独立场景 `scenes/labs/dressed_character.tscn`，F1全身、F2面部、F3后侧。

### 重建与验收
```text
python tools/character_visual_lab/dressed/prepare.py --blender <Blender 4.2+ executable>
```
建议测试过的 Blender 4.3.2。可选 `--mpfb-archive`、`--asset-archive` 指定原始缓存包，避免重复下载。脚本只在临时隔离配置构建固定 MPFB 安装、生成二进制，不修改现有 Blender 配置，不覆盖已生成目录；产物在原 gitignore 的 `artifacts/character_dressed_lab/`，包含可编辑 .blend、原GLB与不透明材质校准GLB、源资产 manifest hash 与CC0许可。生成失败不发布部分目录。源码入库，二进制/上游程序/原始包不入库。 
```text
godot --headless --path . --script res://tests/dressed_character_contract.gd
blender -b --python tools/character_visual_lab/dressed/render.py -- --asset-dir artifacts/character_dressed_lab
```
Godot可执行文件使用实际4.7.2路径。渲染为CPU审查，不需GPU。下轮优先D2：真实普通姿势/衣着形态验证和针对目视瑕疵的小改动；先解决素材和变形问题，再做纹理预算和资源LOD，对比原始数据保真，未达写实目标不推广。

## D2a · 裤脚夹层修复与鞋面材质

D1全身渲染观察腿下部两处浅色斑。实际导出GLB同机位近拍，与仅在 Blender 审查中隐藏鞋袜层的对照：斑点随鞋层消失，确认来源是鞋袜上沿与裤子表面穿插，并非裤子UV原贴图。鞋面原粗糙度 .20 过于闪亮。用 Blender 对外观数据量化检查真实夹层：在原始上袜148个采样顶点中，右侧6个顶点沿最近衣物表面法线外侧超过1mm，最大约2.58mm；不是完整连续曲面碰撞检测。

- 首个20%平滑内收候选仍在近拍留下较小浅斑，因此不选用。第二轮固定原鞋模型上袜中心，0.09–0.16m 区间平滑过渡，以上部隐蔽袜层35%局部内收，重算相应法线；原下部1566个顶点逐字节不变，仅172个上袜顶点位置/相应法线局部调整，最大22.94mm。原鞋粗糙度 .20→.58，原纹理、拓扑、骨架权重、关节、所有其它二进制范围不变。候选 SHA256 `add076e560d40b86ddbdc979b0aafc6477a1c4f9bca7c14f4edfbc53216da474`，同源重跑字节一致。严格限定D1已验证的源GLB SHA，不适用于别的鞋或人物，保持原文件。
- Blender CPU 24 samples 同机位实际资产近照对照：原两处明显白斑消失、鞋面由刺眼大片反射变得更接近旧皮革/布鞋；未观察到新的明显白斑。此处仍保留袖口/裤脚原褶皱和原鞋形。原生 GPU 画面和更多动作未验收。
- 真实 Blender 骨架三种静态普通姿势（静止、左右轻微迈步姿势）变形后，逐姿势148点，用实际衣物网格BVH最近表面法线投影；原始三姿势均6个超过1mm（约2.58mm），候选三姿势均0个，不能当成完整走路/无所有穿模证明。没有运行时玩法或物理交互变动。
- Godot 4.7.2 隔离场实际候选加载及 A/B 单个模型切换47/47合同通过，零ERROR/WARNING；保持 47,214 三角形、53骨、9有skin和纹理mesh、4不透明材质，F4原始/候选、F5裤脚近机位；有新产物才优先展示候选，缺产物仍可用原D1，不改原游戏。未声称帧率/显存下降。

本地重建（先有 D1）：
```text
python tools/character_visual_lab/dressed/fit_shoes.py
blender -b --python tools/character_visual_lab/dressed/ankle_pose_audit.py -- --asset-dir artifacts/character_dressed_lab
godot --headless --path . --script res://tests/dressed_character_contract.gd
```
保留原始GLB不覆盖。实际鞋层定位及前后图可重跑：`blender -b --python tools/character_visual_lab/dressed/render_ankles.py -- --asset-dir artifacts/character_dressed_lab --variant original`（候选 fitted；诊断遮鞋时 `--hide-shoes`）。下一步D2b普通人形动画、D3纹理/网格预算，仍需质量对照，不增加无关功能。


## D2b · 普通动作适配：真实像素验收拒绝坏候选

先复用 C1 的 Quaternius CC0 原四条普通动作精确裁剪资产（SHA256 `08d3dcb5fba5f1c498cfb42e75b2b68af9c5d78d8c3715a6bea69ef84ba44b57`，“Idle”“Idle_Talking”“Walk”“Walk_Formal”对应原片段）与D2a固定拟合着衣人形。参考 [Godot 4.7 官方骨架重定向](https://docs.godotengine.org/en/4.7/tutorials/assets_pipeline/retargeting_3d_skeletons.html)，先在独立测试工程把两个53骨架经 Humanoid BoneMap 重命名、调整轴和静态轮廓，实际共享动画；9相位测量旋转角差最大约0.0012rad，归一化髋部位置差小于6e−8。但使用真实导出的动作GLB在 Blender CPU 渲染发现**严重领口/胸前穿插、手指破碎拉伸、鞋底浮起**（原实际网格鞋底最低点约0.072–0.1m），因此**明确拒绝该方案**。不能凭角度一致就推向产品。该失败实验只在临时隔离项目，没有入库其映射或资产。

改为在 Blender 使用原始 D2a 骨架、身体与衣服形态不动，通过原源普通动作采样，按目标原骨轴和肢段方向求解局部旋转、按髋部高度比例映射源相对位移，仅迁移普通身体动作。目视比较原骨架候选、轻微放松手指候选、最后目标手腕静态休息姿势候选；选用最后一版（手腕局部旋转取原始休息姿势、随前臂运动，不迁移源手腕扭转，四指各三段固定温和放松，仅用于艺术展示），消除了明显爪状姿态。手部精细运动仍为固定中性近似。三条保留片段 idle/普通walk/formal walk，Idle_Talking 暂不采用（最初方案采样也观察到袜层越界）。不使用其他动作或骨骼控制逻辑。

### 无损保留真实 D2a 外观数据

- 30fps采样分别76/41/41帧，源2.5s、1.3333s、1.3333s；22身体/手腕旋转通道、24固定手指姿势通道和仅髋部一条位移通道，每段47通道。没有复制全骨骼位置、缩放、真实操作或其他功能。独立本地烘焙和重打包，不修改源模型。
- 从 Blender 导出中只提取白名单动画 channel/accessor 到准确 D2a GLB。对53骨原始节点名称与层级、局部平移/四元数/缩放核对误差分别≤3.73e−7/1.14e−6/6.56e−6；**原全部二进制数据前缀逐字节一致，原节点、皮肤、几何、材质、贴图、原accessor/bufferView记录全部相等**。固定鞋袜校准保留。候选21,235,496 B vs 原21,153,028 B，仅增加82,468 B（约0.39%文件大小），SHA256 `abd528bdbe74357f00de2a2628295065a9855bcc5525aa31fa4530be6b484174`；真实隔离重建同SHA逐字节一致。模型仍53骨、9加权网格、47,214三角形、10纹理。
- 用实际最终烘焙GLB重新导入 Blender，3个普通片段每段12相位的实际皮肤变形：148袜上沿顶点×36相位，最近衣物表面法线投影超过1mm的采样全部0（非完整连续曲面穿模证明）。实际脚底最低点原始采样范围 idle −0.03651→−0.03541m、walk −0.02989→−0.01272m、formal walk −0.02977→−0.01451m；艺术展场按每片段固定展示Y偏移 +0.0366/+0.0299/+0.0298m 让最低抽样贴地、残余≤约17.2mm。不做每帧补偿，不代表完整步态、脚滑修正或正式控制器。Blender CPU 32 samples 480×600同实际导出源待机及两步行关键相位渲染，目视领口/手指不再出现首方案明显破坏，手腕自然度改善；不是游戏实时图像。
- Godot 4.7.2 官方版本真实D2b独立场景，**125/125**离线断言通过，零ERROR/WARNING，包含原D1/D2a回归、三真实片段时长和实际骨骼旋转、53骨全有限、9加权网格与原三角形数量、静态恢复单一骨架。F6 idle、F7 walk、F8 formal walk、F9回静态，切换0.28s混合。没有实际运行项目角色、GPU或任何游戏行为。

### 使用
```text
python tools/character_visual_lab/prepare.py
python tools/character_visual_lab/dressed/fit_shoes.py
python tools/character_visual_lab/dressed/prepare_motion.py --blender <Blender 4.3.2 executable>
godot --headless --path . --script res://tests/dressed_character_contract.gd
```
已有各资产时直接保留；需先完成D1。prepare_motion 使用隔离 Blender 配置、准确两个输入SHA，生成可回退的本地 `human-motion.glb`，原D1/D2a不覆盖。可使用 `--source`、`--target` 提供已经准备的精确GLB。实际姿态审计与渲染可运行 `blender -b --python tools/character_visual_lab/dressed/audit_motion.py -- --asset artifacts/character_dressed_lab/human-motion.glb --out motion-audit.json` 和 `blender -b --python tools/character_visual_lab/dressed/render_motion.py -- --asset artifacts/character_dressed_lab/human-motion.glb --out motion-preview`。下一轮按计划独立做纹理资源预算，不改当前身体骨架和动作数据。


## D3a · 纹理预算：近看保真与更轻候选

从 D2b 确切 SHA 的完整真实动作 GLB 建立两种独立资产，目标仅压缩模型文件字节，不改变原人物几何/骨架/贴图语义或动作。使用 Pillow 逐张解析原10纹理，确认为不透明漫反射的衬衫、鞋、舌、皮肤四张以 JPEG quality95 4:4:4 保存；原高精法线、眼睛、眉毛、睫毛、头发、牙齿等透明纹理在保守档**原数据不改**。源 RGBA 不透明图逐张验证 alpha 全255 后方转 RGB，原透明图不误转 JPEG。紧凑档额外仅头发/牙齿2048→1024保留alpha、舌1024→512，不修改法线纹理。生成两份真实 glTF Core PNG/JPEG 模型资源，源文件不改、仅重排 bufferView 字节偏移；239个非图片 bufferView 数据逐字节一致。nodes/skins/meshes/materials/textures/samplers/animations/accessors/scenes 元数据逐项相等。无玩法/物理改动，无新外部素材。

| 独立预算档 | GLB大小 | 文件减少 | 全部源纹理像素 |
|---|---:|---:|---:|
| D2b原始 | 21,235,496 B | – | 24,641,536 |
| conservative | 12,537,928 B | 40.96% | 24,641,536 |
| compact | 10,115,672 B | 52.36% | 17,563,648（−28.72%） |

- 保守档四张重新编码纹理源RGB PSNR 44.82–46.27 dB。紧凑档头发和牙齿下采样再上采样时源RGB PSNR 27.73/20.80 dB、alpha RMS11.95/10.47，不能因为当前缩小画面看不出就保证所有近景。建议近脸优先保守档，紧凑档远距离候选，原始继续保留。**文件字节与源像素计数不是GPU实际显存或帧率**，JPEG也不保证运行时纹理占用减少。
- 实际导出的三种 GLB（原、保守、紧凑）在 Blender 4.3.2 CPU 重导入相同 idle 相位，固定底面偏移/光照/相机/随机种子32 samples，640×640脸/上衣。目视保守档脸部与衣服纹理基本无可辨别变化；紧凑档同画面仍相似但远近多视角/细发丝/口腔未验证。固定图RGB RMS分别0.396/0.457（8bit）且 PSNR56.17/54.94dB，仅这次离线近脸画面差异。实际纹理和渲染审查均通过保守候选；紧凑是实验档。
- Godot 4.7.2 真实独立模型切换、同普通片段/相位、复现原法线2048及头发不同分辨率、53骨及9个mesh、原D2a/D2b合同，**144/144**断言、零ERROR/WARNING。F10循环已准备的原始/保守/紧凑；切换只展示一个模型、相位不重置，旧资源释放不宣称GPU实际释放/显存；缺预算候选继续使用原始。图像质量和三角形/动画不因PNG/JPEG封装混淆。

### 可选重建和检查
```text
# Pillow 是独立素材工具依赖，不是游戏运行时依赖。
python tools/character_visual_lab/dressed/texture_budget.py --profile conservative
python tools/character_visual_lab/dressed/texture_budget.py --profile compact
godot --headless --path . --script res://tests/dressed_character_contract.gd
blender -b --python tools/character_visual_lab/dressed/render_budget.py -- --asset artifacts/character_dressed_lab/human-motion-conservative.glb --out budget-preview.png
```
原始GLB不覆盖，按严格源SHA、同源重跑逐字节相同。证据 [d3a-evidence.json](d3a-evidence.json) 含每张真实纹理散列、尺寸及编码误差。后续若做网格预算，只做独立视觉LOD及像素/形变对照；不因文件变小宣称实际运行帧率提升。


## D3b · 独立几何LOD：只先降低刚性口腔内部几何

D3a 的真实人物47,214三角形中，牙齿7,120、舌448是较高但没有表情/口腔动作的内部模型。实际逐顶点检视源GLB：牙齿4,494与舌253顶点均只有一个权重为1的头骨（skin joint44，原53骨）。因此优先做低风险、可证实的刚性内层几何候选；避免先大面积简化受多骨影响的服装、手/脸/头发。不能假定所有角度永远看不见口腔，所以保留全量几何，仅在独立普通动作艺术场提供显式低档。

- Blender 4.3.2 对真实牙齿/舌源网格采用 Collapse decimate 比例25%/50%，源权重原本严格刚性，生成的新网格仍100%绑定原头骨。牙齿7,120→1,780三角形、4494→1465顶点；舌448→224、253→137。再把两个处理后的primitive accessors回填到**准确 D3a 保守纹理 GLB**，不是用 Blender 重新导出整个人物替换。原节点/骨架/材质/纹理/动作/mesh metadata逐项一致，237个其他bufferView数据逐字节相等，仅12个口腔几何bufferView变更；没有新图、骨、动作、功能。源47,214→41,650三角形（−11.78%），对应GLB 12,537,928→12,340,996 B（−1.57%；相对D2b原始文件约−41.88%）。不是GPU显存、FPS或真实draw-call结果。
- 实际几何静态双向采样：牙齿原→低逐4494顶点到最近表面p95=0.478mm、最大1.176mm，低→原1465顶点p95=0.421mm、最大0.715mm；舌原→低253顶点p95=0.255mm、最大0.391mm、低→原137顶点p95=0.217mm、最大0.296mm。这里只是离散顶点与表面最近点距离，并非完整曲面Hausdorff或所有开合口形变的误差。两网格都保持头骨刚性，原动作字节不变。
- Blender CPU 实际保守/低档动作GLB各三幅512×512固定同seed 32samples、同光照、idle同相位的正面和斜侧超近脸、walk同相位全身。全身逐像素RGB完全相同；近脸正面/斜侧RGB RMS 0.0264/0.0350（8bit），目视此闭口普通姿态没有可辨别口腔变化。未做说话张口/极端相机或原生 GPU；保留原完整档。
- Godot 4.7.2 实际独立场新增几何候选切换，保持动画相位、骨架/部件数量、法线/头发纹理尺寸以及两口腔网格每顶点head刚性；**161/161离线断言通过**（含D2b/D3a回归），零ERROR/WARNING。同一源重建候选字节一致，SHA256 `5c65e52f1bc17e4d9e2991331d26f049657d2810769dd5e504d2712616887fbc`。新增F10 `conservative_low` 供与保守同纹理全几何档对照。同一时刻仅展示一个，原角色和真实游戏设置不变。

```text
python tools/character_visual_lab/dressed/prepare_oral_lod.py --blender <Blender 4.3.2 executable>
godot --headless --path . --script res://tests/dressed_character_contract.gd
```
先按D3a准备保守资产。实际几何审计 `blender -b --python tools/character_visual_lab/dressed/audit_oral.py -- --source artifacts/character_dressed_lab/human-motion-conservative.glb --candidate artifacts/character_dressed_lab/human-motion-conservative-low.glb --out oral-audit.json`；同机位 `render_oral.py -- --asset <对应GLB> --out <目录>`。原程序和源数据不变，不覆盖已有生成物。下一步若探索多骨服装简化须单独核对实际姿态变形与轮廓，不能只看面数。


## D3c · 多骨服装远观LOD：从实际变形筛选比例

在 D3b 低口腔档基础上，真实日常衣着 mesh（包含衬衫、裤子，16,672三角形）拥有多骨权重，不能像刚性内部牙齿那样直接大幅简化。用 Blender 4.3.2 本地独立候选在休息姿态进行 Collapse decimate、保留原有插值骨权重；试了65%和80%三角形目标比例。仅回填筛选后的**单个服装primitive**，不使用重新导出的整个角色。原骨架顺序、53骨、节点层级/原材质、原九个网格引用、动画、原贴图、口腔与其余模型不变；本步243个非目标bufferView逐字节相等，只6个服装bufferView替换（含顶点、法线、UV、关节、权重、index）。

实际 Blender 三普通clip × 8相位的双向采样最近表面，以及原衣物内层皮肤点、袜上沿点筛查。每相位实际骨骼变形，比较相同动画相位的源和候选。误差单位mm；不是连续曲面 Hausdorff，也不是全姿态/物理碰撞。

| 候选 | 服装三角形 | 源→低最高相位p95 | 源→低最大 | 低→源最高p95 | 低→源最大 |
|---|---:|---:|---:|---:|---:|
| 65% | 10,836 | 0.521 | 10.513 | 0.330 | 2.940 |
| 80% | 13,337 | 0.280 | 6.261 | 0.146 | 5.459 |

65%候选源→低最差点位于躯干部侧方，在步态中多骨变形的局部误差较大；32个生成顶点在导出前拥有超过四个权重。80%候选11个生成顶点超四权重，最高舍弃权重约0.01418，实际 glTF 四权重归一化。两候选采样中袜沿超过1mm外侧均0，与源一致；原在衣物内侧的可用皮肤样本没有出现新>1mm外侧点。该指标只覆盖选定区域与24相位，不保证所有穿模。

- 同光照、随机种子12、同32 samples Cycles CPU真实模型4个固定视图（领口idle、步行两帧、裤脚近景），原低口腔高服装对照：65%固定图RGB RMS约1.31/0.71/0.70/1.24；80%约0.77/0.44/0.44/0.80。实际80%近看褶皱、衣领和裤脚轮廓与原接近，未见明显新增白斑；65%虽然更省，但局部形变误差较大。**选择80%作为谨慎远观服装候选**，更高质量的原服装档保留。固定画面指标并非所有角度真实原生效果。
- 合并 D3b 两内层几何和该服装候选后，源全角色47,214→38,315三角形（约−18.85%）；D3b 41,650→38,315，文件12,340,996→12,233,520 B，较 D2b 原21,235,496 B 减约42.39%。文件体积与几何数量不是实际GPU显存或FPS。SHA256 `944b2ca642ba539b6df5af76550e3728c1fb1e46c178694e079695577bd9c8d5`，同源真实重建字节一致。
- Godot4.7.2独立实际模型加入可选 F10 `conservative_far` 档，与保守全服装/低口腔档对照，保持动画与相位；全部实际服装skin权重归一化且关节索引有效，实际三角形预算、口腔刚性、9 mesh、53骨及源测试通过，**179/179**离线断言、零ERROR/WARNING。未修改主游戏，无GPU/实际全场FPS证据。保守档适合近观，far档仅作为独立候选，不自行接入角色或自动切换逻辑。

```text
python tools/character_visual_lab/dressed/prepare_cloth_lod.py --blender <Blender 4.3.2 executable>
godot --headless --path . --script res://tests/dressed_character_contract.gd
```
先准备D3b。真实动作姿态审查：
```text
blender -b --python tools/character_visual_lab/dressed/audit_cloth.py -- --source artifacts/character_dressed_lab/human-motion-conservative-low.glb --candidate artifacts/character_dressed_lab/human-motion-conservative-far.glb --out cloth-audit.json
blender -b --python tools/character_visual_lab/dressed/render_cloth.py -- --asset artifacts/character_dressed_lab/human-motion-conservative-far.glb --out cloth-preview
```
保留原资产供逐相位比对。证据[d3c-evidence.json](d3c-evidence.json)。后续优先考虑真实布料和手部视觉表现、集中回归；不再盲目压缩。

## D4 · 独立近手臂美术研究：真实衣袖与皮肤

不是原游戏的角色、交互或控制。用 D3a 保守日常人物资产，仅截取左右手和普通衬衫袖口/上臂衣料，保留源 CC0 素材许可与来源链。手来自原手部两个完整几何连通块，衣袖来自臂部骨骼权重筛选的三角面。实际纹理、UV、法线、肤色、骨权重、13个原手部 morph 和53骨层级/绑定矩阵保留；截取了两个网格（双手6,472三角形、两袖4,148三角形，共10,620），三张原纹理。非手臂部件不显示，两个固定近景中衣袖根部位于画边或外部。

在 Blender 4.3.2 单独制作两段两秒普通空手动画 OpenHandsIdle / OpenHandsLift。只回填30个手臂/手指关节的旋转通道（不复制平移、缩放、其余身体原动作或模型重导出网格）；最终保留静态子集 BIN 的全部5,106,724字节，文件5,148,484字节。Godot 导入时移除无变化通道，剩28个旋转轨道/clip。
实际最终GLB重新导入 Blender，以固定摄影机、800×450、32 samples Cycles CPU渲染两帧，与制作时原画面8bit RGB RMS 0.0278/0.0338；目视手部和布料细节、剪影接近。初始重导入预览错误未选择实际动画，修复后重新渲染不同相位；仅这两帧，不能证明全相位无穿模或实际Godot画质。
独立场景与Godot 4.7.2实际GLB离线合同 **76/76** 通过，零引擎错误/警告。只提供固定视角、两段普通手部美术展示，无持物、无物理体、无游戏角色接入。

```text
python tools/character_visual_lab/dressed/prepare_arms_study.py --blender <Blender 4.3.2 executable> --source artifacts/character_dressed_lab/human-motion-conservative.glb --output-dir artifacts/character_dressed_lab
godot --path . res://scenes/labs/dressed_arms_visual.tscn
godot --headless --path . --script res://tests/dressed_arms_visual_contract.gd
```

先准备D3a保守档。F1/F2切换普通空手展示动作，运行时仅加载一份本地GLB资产；原正式场景无改动。保留高几何/高纹理真实来源，后续如需扩展艺术动作，应继续在独立展台做多相位真实可视接受。证据[d4-evidence.json](d4-evidence.json)。

同一源重新执行完整准备流程，最终GLB SHA256 字节一致：`307c7c4a00bf1f1efa1693e15d2ad5ee6fd0c678691459cf4a10be248bc4646e`。
