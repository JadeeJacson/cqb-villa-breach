# 第二个24小时 · Q阶段：视觉统一、环境细节与渲染预算

时间窗口：2026-12-26 08:13:36 至 2026-12-27 08:13:36（UTC−6）。同一 [draft PR #91](https://github.com/JadeeJacson/cqb-villa-breach/pull/91)，基准 `11d6657b61d2328066fd0adf5fc25cf48e6b86b2`。不修改 main，不新开 PR，不合并。P11 的 17/17 隔离合同、12,806 断言是当前基线，不是 native FPS 数据。

## 优先级及交付目标
| 阶段 | 时间预算 | 具体工作与候选验收 |
| --- | --- | --- |
| Q1a：统一材质审计 | 0–4h | 审查五场景已接入的 PBR 材质入口、纹理线性均值、底材 tint/粗糙度、normal/ORM 使用和局部/世界投影。优先处理真实已证实的白模、色偏或重复采样；利用已有24张纹理，不全图统一配色。针对问题生成可重复的小型材质对照及属性/采样预算报告。 |
| Q1b：整体照明、反射审计 | 4–8h | 只审查现有纯环境美术和独立材质检视场；整理 tone mapping、环境反射与灯具视觉材质的统一规范。确认镜面/玻璃等特殊材质不被普通表面处理覆盖；光照控制或材质校准先在独立非战斗展场、保持原游戏可见性和参数不变。避免重复实时镜面、提升影灯/GI成本；无真实原生反馈则不改正式光照。 |
| Q3a：资产及共享资源预算 | 8–12h | 挑选一个可验证的普通装饰 mesh/material 重复、纹理生命周期、数组和批处理问题，保留源几何与其他功能。可用相同材质/数组共享与弱缓存；记录唯一资源、逻辑数组大小、CPU分组、重复装载/释放。 |
| Q3b：LOD/HLOD与画质配置 | 12–16h | 参考官方示例设计仅非战斗独立展示物的 LOD 对照、单独预算开关。只在有真实GPU与画面证据时才声称收益；不全局启用遮挡剔除，不改角色、任务、射击、AI、视线、碰撞、可通行性。现有画质档保持；只将新实验的成本与画质设置对应。 |
| Q2：环境动效试点 | 16–20h | 在独立美术展场试做一种低预算细节，例如已扎根装饰叶片的顶点形变或非战斗布料微动；固定根部、有限位移、无每物件逐帧脚本/物理。可选独立展场局部尘埃，静态 scene 不影响游戏能见度；无GPU/视觉证据时只保留隔离实验，不迁移到游戏。 |
| Q4：验收收尾 | 20–24h | 更新原一键视觉合同白名单，重新跑受影响合同、重点旧合同并记录实际版本与范围；生成新旧候选、素材来源、回退、成本/限制清单。若无独立可验证的有效问题，提前收尾而非凑阶段。 |

上面的时间是工作顺序和预算，不保证每项都需要改代码。先落地实际问题，原始资源/快照和历史 M/N/P 对照不覆盖；每个候选设显式回退开关，单一 PR 按验证通过的切片提交。不得改战斗、枪械、AI、导航、任务、伤害或物理交互判定。所有新增或调整仅限艺术、非战斗环境渲染和资源效率。不能取得 RTX 原生画面/性能时，清楚标注 headless 是结构与资源验证，离线预览不是游戏原生截图；不伪造 FPS、VRAM 或 draw calls。

## 开源实现的吸收清单（先参考，后验适配）
* [Godot official Graphics Settings](https://github.com/godotengine/godot-demo-projects/tree/master/3d/graphics_settings)，[源设置脚本](https://github.com/godotengine/godot-demo-projects/blob/master/3d/graphics_settings/settings.gd)：用其分离 renderer 能力与选项应用的做法，借鉴独立展场配置、画质成本记录，不覆盖游戏已有设置。
* [Godot Global Illumination](https://github.com/godotengine/godot-demo-projects/tree/master/3d/global_illumination)：借鉴固定场景 GI/ReflectionProbe/SSIL 比较，不盲目启用。 [Calinou/godot-reflection](https://github.com/Calinou/godot-reflection)：真实工业表面与 Forward+ 反射对照的研究方法。其地图 CC BY-SA 3.0 且其他资产另核，不复制地图素材。
* [Godot Occlusion Culling & Mesh LOD](https://github.com/godotengine/godot-demo-projects/tree/master/3d/occlusion_culling_mesh_lod) 与 [Visibility ranges](https://docs.godotengine.org/en/stable/tutorials/3d/visibility_ranges.html)：借鉴可切换 A/B 与距离层级、透明过渡开销。仅独立纯视觉装饰对象对照，不能因游戏本身结构而默认剔除。
* [Material Maker](https://github.com/RodZill4/material-maker) (MIT 除另注明)：PBR 通道分离、参数化材质和烘焙思路，优先复用已有24张 CC0 素材，非运行时插件依赖。
* [Godot 3D Particles](https://github.com/godotengine/godot-demo-projects/tree/master/3d/particles) / [Volumetric Fog demo](https://github.com/godotengine/godot-demo-projects/tree/master/3d/volumetric_fog)：学习小规模局部效果、材质与粒子预算；仅独立展场，不给实际游戏区域增加阻挡能见度的雾尘。
* [Overgrown Subway](https://github.com/mikatomik/Godot-4-Overgrown-Subway-Demo)：学习统一场景色调、材质和贴花组织。其资产是混合许可，包括 CC BY-NC 的藤蔓等，[LICENSE](https://github.com/mikatomik/Godot-4-Overgrown-Subway-Demo/blob/master/LICENSE)，只参考设计，不导入资产。
* [V-Sekai planar reflection](https://github.com/V-Sekai/godot_planar_reflection)：原实验已有平面反射基础，仅审读展示场反射质量/成本；可选精确投影依赖引擎分支，不移植引擎补丁，不新增实时镜面于游戏。

官方 demo 项目 [MIT 许可](https://github.com/godotengine/godot-demo-projects/blob/master/LICENSE.md)；master 滚动，实际借用先选 Godot 4.7.2 兼容提交、锁定 SHA、核对每个资产条款并注明许可证/出处。以上是参考候选，不等于已接入。优先自行实现可验证的最小切片而不是整包引入；无明确许可不导入。

## Q1a · 统一材质审计：木纹双乘压暗与原色锚点差异

源提交 `ea4870d9ff5300648c37ced58166fa865c066c37`，2026-12-26 10:08（UTC−6）轮次。新增可复用只读素材统计工具 `tools/audit_scan_materials.py`（QA可选依赖 Pillow，非游戏运行时依赖），按原 manifest 逐一验证 SHA-256、字节数和尺寸；25个实际文件另核 Git blob SHA。先测全部8组24张原 CC0 贴图，2/2 合成 WebP、通道与损坏 hash 回归测试通过。[结构化结果](q1a-scan-audit.json)。复跑：`python tools/audit_scan_materials.py --out scan-audit-new.json`（输出必须不存在）。Albedo按sRGB解码后按256级通道直方图精确计算线性均值，法线/ORM按原数据通道统计、不作sRGB解码；不测GPU或实际显示像素。

| 扫描素材 | Albedo 线性平均亮度 | ORM G平均粗糙度 | ORM B平均金属度 |
|---|---:|---:|---:|
| Wood062 | 0.0945 | 0.6781 | 0.0108 |
| Fabric082A | 0.4744 | 0.8532 | 0.0050 |
| Concrete026 | 0.3024 | 0.5264 | 0.0074 |
| Plaster001 | 0.6580 | 0.7904 | 0.0011 |
| Tiles078 | 0.2570 | 0.0690 | 0.0029 |
| Tiles085 | 0.0484 | 0.5562 | 0.0074 |
| Metal010 | 0.2570 | 0.4300 | 0.9949 |
| Cardboard001 | 0.2936 | 0.6428 | 0.0057 |

对实际五环境已改视觉入口的静态审计：
- 商场 M1/M4 `mall_visual_profile.gd` 的普通木制展台色通过 `realistic_surfaces.finish` 与 Wood062 相乘，浅木虽 tint #fff0d6，扫描自身已深。按 sRGB tint→线性后逐通道乘扫描均值，再点乘 (0.2126, 0.7152, 0.0722)，它的材质输入平均亮度保留未贴图 tint 的9.57%，深木9.70%。M4 已对真实地砖的极低 raw roughness 设钳制 [.36,.75]；防止将本身抛光的纹理按原 .069 roughness 盲目套用。后勤旧砖原材质很暗，先保留场所风格。
- 电视台 N1 `site_scan_profile.prop_set` 同样用已带颜色的默认 StandardMaterial 与木/织物相乘。实际 `PropMaterials.default` 源及九包 material_defs 检查五角色无覆盖。普通木/浅木/深木输入亮度分别保留10.12%/9.88%/10.04%；织物及深织物约47.51%。这证明 Albedo 双乘显著压暗的候选风险，不代表已观察到真实游戏黑屏。玻璃、自发光、原贴图、金属不参与此次调色。
- 北仓 P1 `surface_scan.gdshader` 已用实测扫描均值归一化；旅舍 P2/P8 `finish_scan.gdshader` / `furniture_scan.gdshader` 也使用中性细节系数，Wood062 实测均值(.1223,.0886,.0710)、Fabric(.4647,.4762,.4854)与既有常量一致。以逐通道实测均值、.65强度和 [.45,1.75] 钳制模拟 P8，Wood平均调制(0.9994,0.9991,0.9989)，织物(1,1,1)，非真实片元采样。
- 别墅 P4/P5 是叶片/家具网格，不是整图扫描材质改造。原 `villa_visual_quality.gd` 已对有贴图的标准材质开启各向异性；上层布料已有程序化纹理，服务区已有独立PBR管线（`villa_upper_builder.gd`/`villa_service_builder.gd`）。不套用商城颜色、不把未改部分冒称已覆盖。

**决策**：第二轮先做普通木材/织物的独立原色校准对照，量化相同真实贴图在原乘色和受控归一化下的色彩与细节；不立即全图提高亮度或更改正式环境的光照。N1和M1的旧材质、兼容路径与历史RTX结果不动。Q1a 无修改游戏运行时或新素材；Q1b 重点将校准与独立材质展场可视化联系起来，按可验证结果选择狭窄候选，避免影响实际游戏可见性。

## Q1a2 · 独立原色校准展场（Q1b 前的实际对照）

源提交 `c26b83a7df971673fbc066c92d1d20012ce3c29c`，12月26日 12:08 UTC−6 轮次。新增独立 `scenes/labs/material_calibration.tscn`，只用于美术校准，不挂载正式地图或游戏环境。取电视台原 PropMaterials 五个普通木/织物颜色、原扫描六张 CC0 纹理以及实际 Q1a 均值。Mall 的乘色 tint 本身不一定是旧原始锚点，不把它当作目标白度。无外部新素材或代码，借鉴官方 GI/Graphics Settings 演示用固定对照场景分离变量的思路。

- 四个对照档：Flat（原颜色锚点）、Raw（贴图直乘）、35% correction（线性域将直乘与归一化混合35%）、Normalized（按 P8 受控相对细节，.65强度和[.45,1.75]钳制）。使用同一个 shader、同一 1.9×.82×.16m BoxMesh、20个材质实例，同一灯与固定正交相机、同一 normal/ORM 输入。三个纹理读取，无新引擎设置、无物理、无每帧脚本。这个工具不声称复刻原 StandardMaterial 光照，而是将 albedo 乘色的影响单独展示。正式游戏材质不变。
- CPU source-pixel 对照 `python tools/material_calibration_preview.py --image material-q1.png --report material-q1.json`，仅模拟线性 albedo 颜色再转 sRGB，不模拟 GPU/法线/光照。实际源色五行各档平均线性亮度相对于 flat：三种木材 raw 9.88–10.12%、35% 41.39–41.55%、normalized 99.91%；两种织物 raw 47.51%、35% 65.88%、normalized 100.0%。[可复跑数据](q1b-calibration.json)。图中保留木纹明暗细节，35%是从旧外观逐步回到原色的可选保守试验档，非默认推荐。
- Godot 4.7.2 ed1daf0bf 真扫描6纹理 SHA256核对，17个未修改的拉取文件Git blob核对；实际隔离资源导入无ERROR/WARNING。独立合同185/185（同一网格/三张纹理/每行原颜色和参数/唯一光及相机/无碰撞），一键runner真实1/1，runner单测14/14。白名单现在18项，历史 `--suite day` 七项保持。运行 `python tools/run_visual_contracts.py --case q1-calibration`。用编辑器直接运行此独立场景（建议16:9），无需启动正式游戏，亦不需要用户逐轮测试。
- 仅 source-pixel 证据和 headless 资源/结构检查，尚未实证 Forward+ shader 编译、灯光画面、GPU时间。没有在正式地图启用，不改变原始灯光、全局色调或材质。本轮结束后继续审查独立展场的反射和质量设置，以固定参数比较，不对照明全局作猜测性调整。

## Q1b · 固定反射/色调映射影棚对照

源提交 `6b530651dbbb6cbd347c2a17712272e8986e0bc1`，12月26日14:08 UTC−6轮次。审读 [官方 GI demo](https://github.com/godotengine/godot-demo-projects/tree/cae8dc567a56d3e7936f171bcb85f0ccb9634ad0/3d/global_illumination) 的4.7项目和说明，按其可开关 ReflectionProbe 对照思路自行实现独立影棚；[Graphics Settings](https://github.com/godotengine/godot-demo-projects/tree/2e50cceea4d46b2547995eef0b3eb5d0b97c83eb/3d/graphics_settings) 仅参考 capability gating。官方 MIT 软件许可证已核对，GI示例地图单独CC BY 4.0；不借用其地图、代码或素材。使用已有 Tiles078/Metal010 六张真实CC0图，另外复用此前原色校准展场的六纹理回归。没有新增外部资产与依赖。

- 独立 `scenes/labs/reflection_calibration.tscn` 只有固定摄影棚面板、同一球 Mesh 的六个材质球（tile介质及steel金属各三档粗糙度 .16/.46/.82，单独固定粗糙度以避免把ORM G纹理混入这一变量），一个正交相机、一个不投影灯、一只 UPDATE_ONCE 封闭静态 ReflectionProbe；面板用于产生可辨识的环境反射，不加真实场景装饰。三个档：F1 Linear 无probe；F2 Linear 开probe；F3 AGX 开probe。前两档只变probe可见性，后两档只变 tone mapper，其他灯光/相机/材质身份几何及曝光相同；不宣称视觉亮度相等。明确禁用SSR、SSAO、SSIL、SDFGI、fog、glow，不增加地图照明开销。Forward+ 非 headless 才允许 F2/F3，其他后端显示不可用并回 F1；未知选项亦安全回退。场景专属配置，不写全局设置或用户资料。支持 `-- --profile=linear|probe|agx` 初始值，编辑器直接运行此场景即可并用 F1/F2/F3 比较。
- Godot 4.7.2 ed1daf0bf 独立导入，32个未修改源blob、12张纹理SHA-256核对。新 57/57，原Q1a2 185/185，runner单测14/14；真实runner两项2/2，零ERROR/WARNING。[结果](q1b-reflection-contracts.json)。测试在 dummy renderer 下另模拟 Forward+ capability=true，检查环境属性切换与不变项，不冒称反射图或实际GPU渲染。白名单19项；原 day 七项不变。命令 `python tools/run_visual_contracts.py --case q1-reflection --case q1-calibration`。
- 当前未实测原生 Forward+、曝光/反射外观及真实花费，不把该研究设置推广至正式地图，也没有改原Open Effects lab或游戏照明。下一个时段优先真实资源开销审计与普通装饰共享，避免继续叠加无GPU验收的反射档。

## Q3a · 同一场景内旅舍花槽饰面网格去重

源提交 `52a556ac0c60757a1778957fa6cc06557ab69051`，12月26日16:08 UTC−6轮次。P6已将原四个花槽的圆柱绿植替换为实际扎根叶片，但 `planter_visual.gd` 每个实例都 duplicate 同一原目录 ArrayMesh 再删同一个 shrub surface。四个槽共四份完全相同的灰槽/木沿网格资源，没必要。选这个已经明确验证的普通装饰部件，不改原始目录、形状、节点、用途或场景可见性。

- `art_finish.apply_planters` 单一美术构建 pass 持有局部 Dictionary，`PlanterVisual.install` 在原完整 recipe/默认材质指针等检查通过后，以实际原 Mesh 资源身份为 key，首次 duplicate 并删旧 shrub 面，后续同源共享已裁剪的网格。不同原 mesh 即使数值一样也不共享。原源 mesh 不动，8份不同种子的连续叶片、soil、所有原材质引用和 AABB/变换/数组不动；一轮结束缓存释放，不增长期全局持有。 `CQB_MOTEL_SHARED_PLANTER_MESH=0` 回 P6 完全独立复制；原 `CQB_MOTEL_ROOTED_PLANTERS=0` 旧外观保持。
- 实际四槽最小隔离项目：唯一普通槽/沿 mesh 4→1，CPU逻辑 packed 数组 10,368→2,592 bytes（减少7,776 B / 75%，**只是该小切片唯一数组**）；原8个叶片网格继续各自不同，源 mesh三面不被改。两个场景分别生成各自共享网格；释放场景后的新 mesh 弱引用存活数为0；同场景故意给一个槽不同源 handle，产生2个独立裁剪资源。不是GPU显存、draw call或帧率。
- Godot 4.7.2 ed1daf0bf 实际原文件32 blob SHA、6扫描纹理manifest SHA256；一次资源导入后真实runner三项3/3（新23、P6 81、P8 1906）零ERROR/WARNING，runner 14/14。首次测试误把 Godot 自动递增的 CollisionShape3D 节点名当稳定标识，经实际 diff 定位后按固定顺序的类型/位姿/尺寸比较，未改变生产代码或放宽几何约束复跑成功。[证据](q3a-planter-mesh-contracts.json)。新增第20项白名单；`--suite day` 原7项保持。单项 `python tools/run_visual_contracts.py --case q3-planter-mesh`。
- 本轮是在已有正式美术适配上的等价资源去重，未增加视觉层级、碰撞或灯光。由于单个切片节省很小，下一轮审查更有价值的真实普通装饰或资源生命周期重复，避免把它包装成整图FPS飞跃。

## Q3b · 独立叶片 LOD 几何与预算对照

源提交 `3d4f42ac21dff3df7f1bb4aaa3817bf1007b1eb0`，12月26日18:08 UTC−6轮次。先查实际别墅两张床的尺寸分别为1.5×1.12×2.2m、1.8×1.12×2.3m，四条纵向和四条横向布缝参数不重复，因此不增加缝线共享缓存。将时间用于独立装饰 LOD 研究。参考 [Godot 4.7官方LOD示例](https://github.com/godotengine/godot-demo-projects/tree/cae8dc567a56d3e7936f171bcb85f0ccb9634ad0/3d/occlusion_culling_mesh_lod)（项目4.7、官方MIT软件许可证已核对）及 [可见范围文档](https://docs.godotengine.org/en/4.7/tutorials/3d/visibility_ranges.html)；只参考A/B和滞回机制，无上游代码、资产或遮挡剔除接入。

- 独立 `scenes/labs/foliage_lod.tscn` 使用真实 P4 原15叶9段 rosette，按原索引顺序每隔3段保留一个横截面，原根部、叶尖、叶片数量、保留顶点位置/UV/颜色/法线和同一不透明材质不变；不是P6减少叶数的compact方案。单个装饰展台（1株、1盆、1灯、1固定35° FOV相机），F1固定全量、F2固定简化、F3自动比较；方向键每次改变固定观察轴距离0.25m，出程>5.5m切简化、回程<4.5m切回，非每帧脚本、不启用透明渐变。此为可控演示的 CPU 事件切换，**不是**已接入引擎自动屏幕空间LOD、HLOD或真正地图可见范围。
- 同一实例源三角形540→180（−66.67%），顶点记录450→180（−60%）；抽样各跳过横截面对相邻保留点的弦误差最大23.29mm（非屏幕空间/完整曲面距离或视觉容差判定），保留法线量化误差最大0.0000723。两个 mesh 同时保存在展场供比较，不能当成内存减少；只有一株节点正在选择其中一个 mesh。阈值只是试验参数，尚未经GPU/实际视觉验证，不传播到任何地图。
- Godot 4.7.2 ed1daf0bf 原 rosette、runner与runner测试3个源文件 Git blob 核验，独立真实导入及新合同1/1（1646/1646断言，零ERROR/WARNING），runner14/14。[结构化证据](q3b-foliage-lod-contracts.json)。白名单21项、历史day七项不变。头部数据为源网格计数非FPS。运行 `python tools/run_visual_contracts.py --case q3-foliage-lod`，独立编辑器场景可自行对照，不要求用户逐项测试。没有改正式游戏的光照、几何、可见性或全局设置；后续继续独立环境动效与收尾。

## Q2 · 独立非物理叶片微动研究

源提交 `fc1860d1d7c1fef0b6b4020c775e7b4f59c34446`，12月26日20:08 UTC−6轮次。在 Q3b 原同一株15叶 rosette 之外另做固定观察的美术展场，参考 [Godot 4.7 spatial shader](https://docs.godotengine.org/en/4.7/tutorials/shaders/shader_reference/spatial_shader.html) 的本地顶点、TIME 与 [GeometryInstance3D边界](https://docs.godotengine.org/en/4.7/classes/class_geometryinstance3d.html) 的 extra_cull_margin；原创小型shader，无外部代码、粒子、雾或素材导入。正式地图、原植栽材质及旧场景未改。

- `scenes/labs/foliage_motion.tscn` 一株原始网格+盆、固定35°相机及同一不投影灯。F1静态（零振幅）、F2固定相位0、F3固定相位π、F4连续4秒周期；同一ShaderMaterial，UV.y平方权重使根部位移严格0，根尖方向缓慢变化，水平位移上限25mm、Y不变。按模型位置产生连续相位差，不用物理、骨骼或每物体逐帧脚本，不增加透明、纹理采样或新灯；场景局部26mm包围盒余量。原平滑法线保留，未重新求变形法线；显示材质仅用于固定比较，不保证与游戏原StandardMaterial亮度相同。TIME受引擎时间缩放，F2/F3用于可重复固定相位。
- 真实450个顶点（其中45个根部）、540三角形，16相位逐点 CPU参考抽样：最大25.0000004mm（浮点误差），全部根固定、水平偏移在26mm扩大边界、源点/索引/颜色/UV/法线数组完全未改；F1零位移，两个固定相位相反。**CPU参考不是 GPU shader执行或实时动画外观验证**；没有帧率结论。运动成本并非零，顶点三角函数增加，视觉效果尚待独立场景原生检查。
- Godot 4.7.2 ed1daf0bf，8个未修改拉取文件Git blob核验，实际隔离导入与runner两项2/2：Q2新16,052/16,052（大量逐点断言，不是16,052独立任务）、Q3b回归1,646/1,646，零ERROR/WARNING，runner14/14。[证据](q2-foliage-motion-contracts.json)。现白名单22项，历史day七项保留。命令 `python tools/run_visual_contracts.py --case q2-foliage-motion --case q3-foliage-lod`。尚不传播到实际地图，后续优先集中回归和证据梳理，不继续堆叠未经原生验证的效果。

## Q4a · 当前源四展场及别墅装饰回归

源提交 `9fe5ca27916250976b25372bd230e13d08ea1ec0`，12月26日22:08 UTC−6轮次。冻结候选，重新从当前同一Git快照拉取四个独立Q展场及P4/P5实际家具与装饰代码、两份实际原家具目录和原纯视觉合同；71个文件全部核对Git blob，Wood062/Fabric082A/Tiles078/Metal010共12张真实CC0扫描图再核 manifest SHA-256 与大小。没有替换原网格/材质或调整生产代码。独立项目一次 Godot 4.7.2 ed1daf0bf 资源导入，六项独立进程回归全部成功，零ERROR/WARNING：

| 合同 | 断言 |
|---|---:|
| P4 原别墅扎根叶 | 54/54 |
| P5 原别墅家具索引化 | 1,981/1,981 |
| Q1 原色校准 | 185/185 |
| Q1 反射影棚 | 57/57 |
| Q3b 叶片 LOD | 1,646/1,646 |
| Q2 叶片微动 | 16,052/16,052 |
| 合计 | 19,975/19,975 |

runner单测14/14；Q1原CPU色带工具重新生成报告，与此前提交的JSON逐字段完全一致（不是GPU图像或显示亮度）。[结构化回归结果](q4a-gallery-villa-contracts.json)。场景隔离运行仅涵盖这6个合同，不宣称22项整仓库都复跑、原生 Forward+ shader 成功或真实帧率提升。下一轮对同一运行时代码的 Q3a 旅舍资源共享及 P6/P8 重点回归；其他历史合同保持 P11 已有证据，未因本轮无关展场变更重做。随后集中区分实际地图修改、独立候选与原生验收缺口。

## Q4b · 当前源旅舍纯装饰合同集中回归

源提交 `5e74f3c088de9b24ca4933cc98631516a7a39712`，12月27日00:08 UTC−6轮次。重新从同一当前Git快照拉取真实旅舍静态美术工厂、原目录、实际普通摆件数据、原美术适配、P6/P8/Q3a合同与必要 shader；48个文件核对Git blob，Wood062/Fabric082A六张扫描纹理再核 manifest SHA-256及大小。使用实际生产美术资源与原合同，不替换网格或新增运行时代码。P8仍排除17个导入模型（不属于普通primitive材质适配）。Godot 4.7.2 ed1daf0bf 一次隔离导入，三项独立进程全部成功，零ERROR/WARNING：

| 合同 | 断言 | 实际复核结果 |
|---|---:|---|
| P6 扎根花槽 | 81/81 | 24→16可见网格、3072→2064三角形、四原形状不变 |
| Q3a 槽身资源共享 | 23/23 | 4→1唯一裁剪网格，10,368→2,592 B逻辑数组，8不同叶片保留，释放后0 |
| P8 普通家具扫描 | 1,906/1,906 | 98件/197面、33原共享网格/214原形状不变，释放后0新材质 |
| 合计 | 2,010/2,010 | 零ERROR/WARNING |

runner单测14/14，[结构化结果](q4b-motel-contracts.json)。Q4a/Q4b仅文档及结果变动，运行时代码相同：覆盖五项新Q合同及四项受关注旧合同，合计两套隔离项目9/9、21,985断言；其中16,052来自微动逐顶点CPU参考，不是独立场景数。原P11 17/17为第一天历史冻结回归，不把两天数量或重复合同相加包装成新22/22实测。当前未运行完整游戏、实际GPU shader/图像/帧时间；没有声称新的性能提升或整图显存变化。后续仅做证据和集中验收入口收尾，不扩充代码范围。

## 后续人物表现计划（文档补充）

用户于12月27日01:02 UTC−6补充第一人称、人物动作、布娃娃及虚构道具外观需求。已列入独立[人物视觉计划](../character-visual-plan/README.md)，从原三项独立实验出发，按普通动画、非战斗人形展示、第一人称手臂外观及虚构装饰道具分开验收。当前Q任务仍按原时间窗口收尾，不改变正式玩法或自动延长。


## Q4c · 冻结候选与集中验收

从 Q4a/Q4b 原 JSON 逐项汇总 9 个不同合同、21,985 断言；与当前 22 项白名单逐一核对，确认 Q2 后至本次收尾只有文档/证据变化。对比 P11 的实际文件范围，明确仅两份旅舍美术源码发生生产改动，四个新增展场仍独立。新增 [集中验收与交接](SUMMARY.md)：交付分类、证据矩阵、单一可选复核命令、四个原生展场及回退。无运行时代码改动，不重新包装为新测试或GPU验收。
