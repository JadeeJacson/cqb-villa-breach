# 24 小时视觉推广与迭代（草稿 PR #91）

2026-12-25 10:04 至 2026-12-26 10:04（UTC−6），用户授权继续推广和改进。起点 `f208412aedd79f8abfec79e43ec6f686e1f236ec`。始终追加一个草稿 PR；main 不动。旧商城 M1–M7、通用材质/缓存/幕布 N1–N3 的开关、数据、证据保存在各自说明。以下只列新的可重复验证阶段，不等于原生 GPU 或正式游玩验收。

## P1 · 北仓 reset 建筑面扫描质感

源码审查：北仓 reset 的 `depot_reset/art.gd` 已有 15 个原库 GLTF（烘焙基础色、法线、ORM）以及专门的工业配色与装饰。原 `geometry.gd` 的混凝土及墙面使用程序噪声着色器，包含真实风格的地面切缝、低反差磨损轨迹、下半段可清洗涂层和局部砖缝，但无扫描法线。这里不删除这些已有设计，也不再给已有真实模型换一套商城配色。

- 新的 `surface_scan.gdshader` 仅替换 `concrete`、`wall` 两个原有结构材质角色，使用已有 CC0 Concrete026 与 Plaster001 的 6 张扫描图，按世界米尺度和面向投影，一片元一个 albedo/GL normal/ORM triplet。原程序细节叠在扫描上；不增加网格、灯、反射探针或纹理源文件。实际源 albedo 线性 RGB 平均 Concrete≈(.312,.306,.241)，Plaster≈(.680,.654,.629)，用于归一化扫描色彩的变化量，保留基色而非重复乘黑。粗糙度、法线和 AO 采用收敛标量；旧网格静态合批后仍使用世界坐标，不受 UV 拉伸。旧其他金属、木纹、纸板和导入 GLTF 材质均保持。
- 仅北仓 reset 的 Geometry 材质入口，原 `surface.gdshader` 完全保留。环境变量 `CQB_DEPOT_SCAN_STRUCTURE=0` 回退（旧/新缓存 key 分开，支持同进程两档），其他地图、原 legacy depot builder 与历史商城档不动。
- 这是从旧未带扫描法线的程序色面迁移到真实贴图的试点，不表示原旧表现是白模，也不把三次纹理采样替代程序哈希说成实测更快。真实 GPU 编译、照明表现和帧时间仍待集中验收。

### 可重复证据

Godot 4.7.2-stable（官方 ed1daf0bf）独立导入实际北仓 level/recipes、生产 Geometry 与原 Art adapter、全 15 个实际库 GLTF 和 6 张扫描图（全部源 manifest SHA256 匹配）。无关门宿主用两档完全相同的空节点，不刷角色，不烘焙导航，不运行完整游戏或战斗。两档走真实 `Geometry.build` 自带的原静态分批；原 1078→194 个网格，三角形 234,124 不变；20 个实际结构材质批发生预期替换，576 个隔离碰撞形状/世界变换/层与尺寸一致，其余各可见网格位姿、AABB、材质引用与数量一致。两档 15/15 原模型实际实例化；未对门宿主做全工程验证。

`DEPOT_SCAN_CONTRACT checks=22 failures=0`。首轮误把源 43 墙段直接当成批次最小值，并重复执行了自动分批，发现真实 `Geometry.build` 已进行 chunk batching 后修正为比较实际原生产批数，不修改任何数据以满足错误断言。复跑全绿。运行：`godot --headless --path . res://tests/depot_scan_structure_contract.tscn`。GPU shader 编译/性能仍未测，当前 CPU 结构证明不等于真正帧率改善。

下一步：选择实际有差异的其他地图或共享家具表面策略。优先采用已有视图的实证而非全局替换；继续复用原素材，无新增用户复测任务。

## P2 · 环廊旅舍原有建筑饰面升级

源提交 `4853a3479bbb4e98bb9141d6bda899e845d18118`。实际 `MotelRingWorld` 继承的 preview build_world 在既有装饰之后调用 `art_finish.apply`；旧 `finish.gdshader` 有双层墙色、腰线、瓷砖网格、地毯程序噪声和混凝土接缝。墙/地毯/露天混凝土仍缺扫描法线，不用商城材质风格覆盖。

- `art_finish.gd` 保持原色、楼层分带、原分配规则以及全部摆件、灯和装饰逻辑。只将原三类饰面改成对应 Plaster001、Fabric082A（近似短织物地毯）、Concrete026；复用原9张 CC0 贴图。旧瓷砖及原屋顶、窗、栏杆和台阶仍不改。织物和混凝土相应板的背面用灰泥，不把地面织物贴到顶板下表面；单片元只选三个纹理采样。世界米尺度、归一化原 albedo 线性均值保留旅舍配色。无新网格、灯、贴图文件或每帧脚本。选定材质的正常贴图/粗糙度/环境遮蔽为视觉候选，不是已证实的 GPU 质量或性能提升。
- `CQB_MOTEL_SCAN_FINISH=0` 回到原 `finish.gdshader`；若纹理输入缺失也保留旧 shader。原结构饰面逻辑抽出为 `apply_structure`，仍由 `apply` 原入口调用。旧材质纹理与额外摆件不变。
- Godot 4.7.2 ed1daf0bf，实际旅舍 82 房间 level、345 墙记录（含10栏杆）、129 楼板及实际 SiteBuilder→Finish.apply_structure；9 张原扫描哈希匹配。禁用预览门，隔离未用门/玻璃行为件占位，不实例化摆件或整游戏。旧档/新档同 616 可见结构实例与504个隔离结构碰撞，逐实例位置、网格 AABB、面数或实例数不变。实际更换 335 墙/窗台/过梁饰面、33 地毯、9 露天混凝土，共377；31 原瓷砖、208 其他材质保持原样。6304/6304 合同断言（包含逐实例和逐参数检查，不是6304独立场景）。`godot --headless --path . res://tests/motel_ring_scan_finish_contract.tscn`。无完整地图 GPU/原生帧率测试。

下一步：检查旅舍实际灯具与天花板的装配关系或非战斗共享视觉资源预算；只做源数据可证明的缺口，不额外堆叠照明。

## P3 · 环廊旅舍的真实顶板灯具装配及共享资源

源提交 `d2b7002f3d405e0cba37ef96e654f7de2fe5d4e2`。原 `preview.decorate`（实际 World 共用）为72间符合条件的房间在 2.65m/5.95m 的原照明位置创建独立发光箱体；对照实际楼板 underside，71个箱体顶面与楼板之间均约 0.4275m 的空隙，另有一个没有满足完整足迹的近距离顶板。属于用户指出的悬空装饰问题，不是增加照明的理由。

- `ceiling_fixtures.gd` 仅创建已有尺寸的发光面板。完整面板足迹加20mm余量必须落在实际几何的最近顶板之下（距离上限0.9m），箱体顶面嵌入板底1mm，与真实顶板接触；无完整支撑就不创建视觉面板。不猜测楼层高度，不放横杠或悬吊杆，不新增碰撞或灯。原72盏室内 Omni 的创建段逐字节相同，位置、颜色、能量、范围不修改；一处无可靠板底的原浮空面板省略，但原灯保留。未改任何玩法逻辑。
- 新档71个面板共用原大小 BoxMesh 与一个原参数光材质，旧档72个各自分配；可见物体仍是普通 MeshInstance3D，不宣称新的批次或真实 GPU/帧率改善。`CQB_MOTEL_MOUNTED_FIXTURES=0` 按原位置、尺寸、原每件资源分配回退。
- Godot 4.7.2 ed1daf0bf 隔离实际完整旅舍 level/geometry 数据、真实新 helper 和原分配条件。72→71可见面板，71/71足迹接触真实板底，原面板中心至顶板底0.45m，72→1独立mesh以及72→1独立material，原面板外观参数不变；含空/不完整/远板和最近板合成对照、默认开关与旧档回退，367/367断言通过。测试脚本首轮有一处推断类型错误，显式类型后复跑无错误。只验证该 helper 和生产调用点差异；未启动完整旅舍或GPU渲染。命令：`godot --headless --path . res://tests/motel_ring_ceiling_fixture_contract.tscn`。

下一轮优先独立其他地图或通用环境视觉预算、资源生命周期；避免仅因阶段数量而堆叠装饰。

## P4 · 别墅室外植栽：从球体拼接到扎根叶片

源提交 `f6d79af625339389eab2482ba6becff7231da8b7`。别墅已有大量成熟导入模型、真实材质和精细家具，不做全图强制替换。实际 `villa_exterior_builder` 读取10行室外家具（7个已包含土面和花槽的 planter、2 bench、1 table）；原 Outdoor kit 每个 planter 的叶形由12个缩放旋转的低模 SphereMesh 表示。选择这一确实可改善的纯装饰视觉入口，移除球体近似但保留原槽体、土面、带饰、位置与材质。

- 新的 `materials/rooted_rosette.gd` 构建三个交错层级的15片曲面叶，叶根深入实际 Soil 顶面3mm，弯曲高度和宽度按原尺寸约束；轻量顶点色保留原 exterior leaf/leaf_light 配色，中央脊和过渡法线，不下载纹理、不用透明卡片、不增加灯/碰撞/每帧代码或修改全局随机数。单叶36三角形，每盒540三角形，单网格单不透明双面材质；全7个共用一个材质。开关 `CQB_VILLA_ROOTED_ROSETTES=0` 回到原12球体，原其他家具不改。
- 实际 Godot 4.7.2 ed1daf0bf 隔离加载原完整 Outdoor/Kit/Art 源依赖及10个实际数据行，未运行完整别墅地图。两档10个家具/原花槽几何变换、101个原碰撞尺寸与变换一致。84→7叶片可见网格（-91.7%），实际叶片三角形6720→3780（-43.75%），7×15=105片曲面叶；15个根/纹理颜色数组/法线/原尺寸边界/固定 local seed 均检查。54/54断言通过。首轮重复网格对比发现测试把64位源高度先转为32位Vector3后再计算土面，改为按源数值计算（生产实现不变），完全重复。使用实际 CourtyardPlanter 旧/新 Godot 网格数组和色参数由 Blender CPU 做并排离线预览，确认曲面轮廓与根部接触；原成熟场景材质、Forward+ 光照、GPU/FPS仍未验收。
- 运行：`godot --headless --path . res://tests/villa_rosette_contract.tscn`。仅局部装饰几何/资源对象/三角形证据，不将此推导为全地图实际 GPU draw call 或 FPS 提升。

下一步：考虑可独立验证的通用环境资源预算或其他差异明确的视觉缺口，不扰动别墅成熟的导入资产或照明质量策略。

## P5 · 通用家具细节网格索引化（现有上层与庭院家具）

源提交 `a2026b04f4cc725bbfce59b8a799c600484e280b`。已有 Kit 的软垫与 quilt 均是索引网格，但通用 bevel（柜板、桌椅、盆槽等倒角零件）及 stitch（连续布缝细节）每个三角形重复提交顶点。这里不是继续堆叠装饰，也不主动清空已有暖缓存（避免未验证的重复建图代价），而是复用 Godot SurfaceTool 的完整顶点记录索引机制。

- 只增加 `SurfaceTool.index()`，同位置但不同硬边法线/UV 的顶点保持分离；不改变三角形顺序、原曲面与材质。原有 mesh 缓存按新旧档独立 key，原 soft_box/quilt 不变。 `CQB_VILLA_INDEXED_DETAILS=0` 回旧非索引形式，同进程回退可用。原光照、碰撞、家具数量、静态叶片逻辑均不变。
- Godot 4.7.2 ed1daf0bf：实际 Kit/Outdoor 实现，20个上层家具、10个室外家具实际记录和上层原四条额外被面缝线；其余场景未启动，使用同一测试材质字典（已从原 Art palette/叶色初始化，未加载整图导入纹理）。原 282 个可见网格，265个隔离碰撞形状/位姿相同；255个使用新索引化的实例（含重复缓存实例）、91个唯一变更网格。展开三角形逐顶点位置、法线、UV、颜色完全相等，所有材质引用和 AABB 一致。受影响实例顶点记录 35,676→24,752（-30.62%）；91个唯一资源的逻辑 CPU 顶点/法线/UV/32位索引数组字节 448,896→344,368（-23.29%，减少104,528字节），不是 GPU buffer、VRAM 或整个地图内存。同样的三角形和实例数，不能宣称 draw calls/FPS 改善。
- `VILLA_INDEX_CONTRACT checks=1981 failures=0`，P4 植栽 54/54 原合同复跑通过。测试首轮类型推断明确化后复跑，无实际生产逻辑差异。命令：`godot --headless --path . res://tests/villa_indexed_detail_contract.tscn`。
- 下一轮考虑更有意义的跨地图视觉资源或环境美术缺口；避免将小幅局部数组节省包装成全局性能飞跃。

## P6 · 将已验证的扎根叶片推广到旅舍庭院

源提交 `d55afd8d306f20caf3186906518529d5e8f02dda`。旅舍实际 catalog 的 `motel_planter` 是2×1.25×1.4灰色槽体、1.8×0.1×1.2木顶沿、两个原 fabric_dark 圆柱体，ArtFinish 另叠加五个悬起的球体叶。实际 props 中恰好4个 `court.planter`。不能直接把别墅小槽尺寸套用，选择该具体 primitive recipe。

- 新 `planter_visual.gd` 验证实际 catalog 完整 recipe（JSON数值类型一致）、原三面材质引用与实际 root kind；不认识的素材保留旧路径。只 duplicate 现有 ArrayMesh，再移除原两个圆柱的唯一 fabric surface；原灰槽和木顶沿顶点/材质完全保留，原共享 catalog mesh 不修改。原顶沿1.3m，在内侧放12mm薄土面，两个10叶紧凑 rosette 根部深入土面3mm。坡度、尺寸、原色与原圆柱高度适配，无新物理节点、纹理、灯光或每帧脚本。P4 helper 增加可选 compact（6段、10叶），P4默认15叶/9段不变。 `CQB_MOTEL_ROOTED_PLANTERS=0` 回原 cylinder+五球路径。
- Godot 4.7.2 ed1daf0bf 实际完整 catalog JSON / props JSON + 原 MotelRingPropFactory、ArtFinish.apply_planters、RootedRosette 及原材质。4个真实槽的原变换、4个原隔离碰撞尺寸与变换、灰槽/木沿两套真实数组材质均不变，共享源三面 mesh 未修改。旧24→新16可见网格；32→20面材质 surface（非原生 draw call）；3072→2064三角形（-32.81%），80片曲面叶。81/81合同通过；P4默认档 54/54回归通过。首轮 catalog 比较发现 JSON 整数解析为 float，与代码整数 literal 不相等，使用准确 float recipe 后复跑，是真实源匹配而非放宽门槛。初次失败不作为完成。
- `godot --headless --path . res://tests/motel_rooted_planters_contract.tscn`。隔离只创建原4个槽，并通过实际美术入口；未启动全图或其他导入模型，未实测GPU、显存、FPS，也未做实际游戏画面对比。

下一轮如有独立的环境视觉／渲染资源缺口可继续，否则优先整批回归、验收基础设施和收尾。

## P7 · 一次性纯视觉回归入口（不要求逐阶段实测）

源提交 `e8b9565e7f8a696533e88a6eefaa95381b8d2731`。此前每个阶段都有可独立执行的 Godot 合同，但需要记住 IDE、script/scene 的不同命令和判定标记，不适合一次集中验收。新增标准库 Python `tools/run_visual_contracts.py`，不修改任何运行时游戏内容、不替换或运行 native FPS bench。

- `python tools/run_visual_contracts.py`：执行16个明确白名单环境视觉合同（商城 M1/M2/M4–M7 + 机位规划、通用 N1–N3、P1–P6）。不运行角色、枪械、玩法、AI或全工程测试。默认检查 Godot 4.7.2，按既有 Windows 路径、PATH、`GODOT` 环境变量或 `--godot` 指定一次。首次编辑器资源导入只做一次，已确认资源导入时可 `--skip-import`。每个 case 单独进程和临时用户 profile，清除该研究的旧回退开关（仅子进程、不中断用户当前设置）。输出目录必须全新，逐 case 保存 stdout/stderr 日志、耗时、退出码、判定标记与 JSON summary；不写用户档案、不自动上传。
- 必须同时满足正确唯一标记、正数断言、零失败、零退出码且无 ERROR 行。超时/缺失标记/重复标记/进程非零均失败；警告单独记数，非忽略错误。版本不符明确报阻塞，除非显式允许比较。可按 `--suite day`（仅P1–P6）、`--case p3-motel-fixtures --case p6-motel-planters` 或 `--list` 选取；完整输出在开头打印的 Output 目录。
- Python runner 14/14 unit tests 通过，包括实际 timeout 日志保存、错误标记、非零退出码、临时 profile、脚本/场景入口。Godot 4.7.2 ed1daf0bf 当前真实源隔离项目通过 runner 的一次实际 import 与4个独立合同进程：P3 367/367、P4 54/54、P5 1981/1981、P6 81/81，4/4，零 engine ERROR/WARNING。隔离未包含整项目、其他 map GLTF/PBR等；不能称16/16完整集通过。
- 自带测试：`python -m unittest discover -s tests/tools -p test_visual_contract_runner.py`。这只证明 runner 的判定/错误路径，非游戏 GPU 验收。

以后方便时只需一次集中验收，不要求逐阶段复测：上述 headless runner 核对结构和素材合同；可选的商城原生对照仍用 `python tools/mall_visual_bench/run.py --order m2,m7`（裸命令是历史 legacy/M1/M2，不包含当前新候选；运行仅覆盖商城，不是全图或 GPU time）。其他地图看一遍正常环境外观即可。

## P8 · 环廊旅舍普通家具真实木纹和织物（不复制基础网格）

源提交 `a8d4ba36ed32204c5ec1e3ab428893504d092e9c`。P2 已改建筑面，旅舍独立 PropFactory 的普通家具仍用无贴图的 StandardMaterial3D。真实 props 240条，其中223条纯 primitive、17条含已导入真实模型；选中14种普通家具（床、柜、桌椅、架等）98条，木、深木、织物三类原始材质角色。不把商城调色覆盖到旅舍，不替换真实 GLTF。

- 新 `furniture_scan.gdshader` 两套既有 CC0 Wood062/Fabric082A 的6张图，物件局部米尺度、轴向投影每片元一个 albedo/normal/ORM triplet；保留原 base_color 和 roughness 锚点。直接把 Wood062乘到原深木 tint 会成近黑，实测线性 RGB 均值约(.122,.089,.071)，Fabric(.465,.476,.485)，归一化并限制明暗变化。以原贴图逐像素计算（非游戏渲染）：正常木纹的平均色乘数约(1.001,.997,.999)，深木(1.001,.997,.999)，织物(1.000,1.000,1.000)，避免大面积降亮度；真实光照表面仍需 GPU 验收。法线和粗糙度变化为候选。
- 仅在实际旅舍 `preview.build_world`（World共享）的原 props.build 后设置 MeshInstance 的 surface override；不修改 default、原共享 ArrayMesh/cache、其他材质或节点，场景共3个新 ShaderMaterial。仅已证实纯 primitive kinds，原材质指针准确匹配，已有自定义 override 或含模型 recipe 跳过。P6庭院花槽、玻璃、屏幕、自发光、金属与原 glTF全保持。开关 `CQB_MOTEL_FURNITURE_SCAN=0`（新场景构建）回原样，不改变其他地图。
- Godot 4.7.2 ed1daf0bf 隔离实际完整 catalog/props、原 Factory、6张真实扫描哈希匹配；实例化223实际纯 primitive 行，17 GLTF 行未实例化且代码明确不处理；98个真实家具/197 surface override，214原碰撞及33个唯一原网格引用、AABB、变换、三角形不变。3个场景材质弱引用在释放所有场景实例后0个存活；默认材质和新创建的原缓存实例无修改。1906/1906断言通过，P6 81/81回归通过，P7 runner 14/14测试通过，真实 runner P6/P8 2/2。未运行完整旅舍、GPU shader编译、原生画面、FPS或VRAM；局部低成本是设计目标，不是实测。
- 一键入口相应新增第17个合同，`--suite day` 现包括7个运行时 P1–P6/P8 合同（P7仅工具）。独立命令：`godot --headless --path . res://tests/motel_furniture_scan_contract.tscn`。下一轮优先整批源回归或有明确证据的通用问题，不无目的加纹理。

## P9 · 最新版本七项环境合同集中回归

源提交 `de726bd881eb928d9a921bcd484c85f9576bd5a2`，2026-12-26 08:11 UTC。此次不扩展运行时功能，按 P7/P8 现有一键入口在同一隔离项目集中验证当前实际源。88个拉取文件逐一验证 Git blob SHA；其中北仓15个真实 GLTF 和12张混凝土/灰泥/织物/木纹扫描图另外通过原 manifest SHA-256 验证。

- `python tools/run_visual_contracts.py --suite day --godot <Godot 4.7.2> --out <new-directory>`：官方 ed1daf0bf，一次成功 import，七个独立进程全部通过，无 ERROR/WARNING。P1 22、P2 6304、P3 367、P4 54、P5 1981、P6 81、P8 1906，共10,715个合同断言（不是10,715个独立测试）。runner 单元测试14/14。
- [结构化结果](p9-day-contracts.json) 保存真实运行记录。北仓原合同注入无关门占位；旅舍 P2 原合同关闭预览门和玻璃行为，隔离项目仅为未使用的两依赖提供类型占位；P8按原范围实例化223个 primitive 记录，不加载17个导入模型。其余实际源和记录无替换。与此前单独隔离验证不同，这次七个合同使用同一当前源快照和一次导入。
- 不代表整个仓库17项合约全部已运行，也不是完整游戏启动或真实 GPU shader 编译、画面、FPS/显存测量。完整主游戏与原生 RTX 验收仍未完成。无新增运行时代码或资产，原回退开关不变。

## P10 · 通用材质、资源生命周期与幕布集中回归

源提交 `0acc1c01c83381e12a03ee7116972401039a1e79`，2026-12-26 10:14 UTC。将 N1–N3 现有合同纳入同一次隔离导入后的三进程回归，检查最新共享材质源未破坏之前的电视台试点。67个原始文件 Git blob SHA 逐一核对，18张扫描纹理独立 SHA-256 核对。实际 TV station geometry/props、九包目录、PropMaterials、PrimitiveVisual、SiteLevelBuilder/Props 和三项原合同均来自该提交；为避免启动无关功能，隔离 PropCatalog 保留原数据合并/查询，create 仅允许实际无碰撞 `curtain_black` 记录走真实 PrimitiveVisual；Effects.mat 为仅提供原材质参数的夹具。未启动完整工厂或游戏。

- 官方 Godot 4.7.2 ed1daf0bf：`--case site-materials --case prop-cache --case site-curtains`，3/3、1186断言、一次导入与全部进程零 ERROR/WARNING；实际 N1 46、N2 1101、N3 39。N1 624条结构记录不变、10角色升级；N2 旧回退档48 mesh/54 material 对新档0/0；N3 3面原幕布共享1个网格、3180三角。与 P9 合计两套隔离项目覆盖10/17白名单合同、11,901断言，仍不是整仓库一键全套运行。
- [结构化结果](p10-shared-contracts.json)；本次不改运行时代码。未实测 Forward+、FPS/显存或商城原 Texture RID 退出警告。后续重点为收尾验收而非叠加无原生反馈的新材质。

## P11 · 商城七项合同集中回归，完成整套白名单覆盖

源提交 `eda4e87e45065882e2bbf1aa96d36b21db97292f`，2026-12-26 12:13 UTC。实际 M1–M7（M3仅机位/隔离目录合同）七项原测试、实际商城几何和完整四层布置记录、真零售目录、两种原植槽模型、实际美术实现；78个源文件 Git blob SHA 验证，24张扫描纹理、两种 planter GLTF 和零售目录分别核对 source manifest SHA-256。原 M4/M5/M7 测试自身的无关模型/字体占位保留；M5两种实际盆模型真实导入。未启动商城运行时，机位合同仅验证原检查工具的机位与目录边界。

- Godot 4.7.2 ed1daf0bf 隔离一次导入、七个进程：M1 79、M2 139、M4 22、M5 65、M6 561、M7 20、M3机位19，共905断言全部通过，零 ERROR/WARNING。[结构化结果](p11-mall-contracts.json)。此次不改运行时代码。
- P9/P10/P11 合计三套隔离源项目覆盖当前 runner 的17/17白名单合同，共12,806断言，无引擎 ERROR/WARNING。P9之后各提交仅新增证据文档，七/三/七项同一运行时代码，非同一个完整游戏项目一次执行。这不是原生GPU验证，也不说明游戏无其他缺陷。

## 集中验收与停止标准

当前视觉候选已完成独立源合同回归，继续叠加未经实机反馈的贴图/网格没有可靠依据。保留同一草稿 PR、原有阶段开关和早期实机对照，不合并 main。用户方便时可一次验收：

1. `python tools/run_visual_contracts.py`：完整仓库上的17项纯视觉合同（已做隔离验证，整项目首次导入与实际入口仍待确认）。
2. 若要性能对照，仅一次 `python tools/mall_visual_bench/run.py --order m2,m7`。保持早期高画质、同机位，查看真实截图及 p95/p99；它只覆盖商城，不代表所有地图或正常游玩 GPU 时间。旧 RTX4060 证据 M1/M2入口 p95 5.71/7.16ms，不能外推 M4+ 或其他地图。
3. 原生画面重点检查商城墙裙/地面/吊顶、电视台幕布、北仓墙地、旅舍家具/灯板、别墅原植槽。一次正常查看即可，不要求逐阶段测试。各候选均有既有阶段回退开关。此前 M1/M2 退出 Texture RID warning 原因仍未定位。
