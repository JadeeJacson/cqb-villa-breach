# 商场真实感改造 · 阶段 M1 / M2（WIP）

用户要求优先商城、尽可能写实、重视性能、阶段性提交同一个 PR #91。不改 main。此阶段已经接入实际商场 `mall_reset_runtime.gd` 与 `mall_reset_dressing.gd`，**不只是技术展厅**。这是一条可回退的材质/局部反射改造，未更动地图坐标、门、碰撞、导航、AI、任务或存档。

## M1 · 已实现

- 共享材质库 `scripts/world/materials/realistic_surfaces.gd`：ambientCG 官方 CC0 1K 扫描，八类（浅色石材砖、旧瓷砖、灰泥、拉丝金属、木纹、细织物、纸板、混凝土），24 张导入纹理。色彩、OpenGL 法线、打包 ORM（AO/Roughness/Metalness）三通道。
- 商场原生结构：`architectural_pbr.gdshader` 按世界坐标米制和面朝向投射。楼板**朝上是石材/后勤瓷砖，朝下是带 60cm 接缝的扫描灰泥天花板**，侧面/墙体沿用灰泥、踢脚和腰线；屋面混凝土；楼梯使用同一材质。无需把楼板再拆成三份网格，避免增加 draw call。
- 家具/装饰原有 palette 改为对应扫描纹理：木桌、货架、钢门框/栏杆、白/米色板材、布料与包装。仍使用原材质缓存、原 MultiMesh 分批。原来源 glTF 已有烘焙 PBR，不覆盖、不改原资产哈希。玻璃透明度/碰撞行为不变。
- 每层一个有限盒投影 ReflectionProbe，最多 4 个，UPDATE_ONCE 且不开阴影，不新增持续更新 SubViewport 或投影灯。收敛既有过强辉光/SSAO 的作者值，不越过 GraphicsSettings 去强开 SSR/SDFGI/体积雾；原 44 个灯和时段能见度参数不改。
- 同一共享库接入 Open Effects 实验室的天花板、立柱/边框、桌面及桌架、展台、布料等，解决用户指出的纯色模型。F3 切换也覆盖这些固定材质。无需先下载原实验室扩展资产就有共享扫描材质；原扩展资产仍可选。
- 分支默认启用新外观，运行前环境变量 `CQB_MALL_LEGACY_LOOK=1` 或场景的 `realistic_visuals=false` 可回退原商场外观。回退测试不依赖重装纹理。

## 证据和性能边界

Godot 4.7.2.stable.official.ed1daf0bf，实际 GitHub 商场四层 geometry/level/retail 导出与对应 SiteBuilder、SiteDoor、Dressing 脚本组成隔离测试；私有完整 checkout 仍缺 Git HTTPS 凭证，未冒称主游戏端到端验证。

- `MALL_PBR_CONTRACT checks=78 failures=0`：实际 352 段墙、141 楼板/屋面、78 门、6 楼梯、8 窗均保留。旧/新结构网格 AABB、世界变换、显式名称、碰撞形状相等。M2 复核发现 headless dummy renderer 不提供真实 MultiMesh 实例矩阵读取（见下文），因此批次矩阵比较改为读取真实 CPU 分批输入，不能代替 GPU 上传检查。首次比较因引擎自动编号（@MeshInstance3D@N / @CollisionShape3D@N）不同出现 2 红；追踪到非持久名称后只归一自动编号，保留真实坐标/形状/显式标签比较，复跑为 78/78。
- 同源售架双实例：39 个批次→39 个批次，127 个几何记录保持一致；物理形状/批次/材料缓存不增。四个静态探针、共享材质、纹理绑定/回退经断言。纹理 24 张、源文件约 2.7 MiB，显式 mipmaps/BPTC 压缩资源磁盘合计约 17 MiB（**不是实际显存或 FPS 测量**）；结构 shader 每分支三张纹理采样而非昂贵三向混合，覆面使用同一网格；材质按需加载，依靠 ResourceLoader 复用活资源。导出预设原为 all_resources；未进行完整发行包导出验证。
- Open Effects 无扩展资产复跑 39/39；验证天花板和工作台实际映射、F3 回退/恢复以及布料复位不会累积材料登记。
- 本轮隔离导入无报告中的 Error/Warning。未在 GPU 上编译并实际捕获 Forward+ 画面；未跑实际完整商城主菜单、导航/战斗回归、RTX4060 的稳定帧率或显存指标。当前只证明独立构建/材质参数与源几何合同，不给生产验收盖章。

复跑（完整工程已导入）：
```powershell
godot --headless --path . --script res://tests/mall_reset/pbr_material_contract.gd
godot --headless --path . --fixed-fps 60 res://tests/open_effects_lab/smoke.tscn
```
查看真实退出码、完成标记、失败数与引擎错误。正常实际运行仍为原商城主入口。

## M2 · 1F 灯具与照明一致性（候选；待实机）

M1 有扫描材质，但原照明是全局大范围、无方向的 44 个 OmniLight，很多发光方块看起来没有灯体或安装点。本轮先做一层小范围候选，不凭隔离数字把方案传播到其余楼层/地图。

- 真正的 1F 北廊、南廊、南入口和四家角店：从当前 `level.rooms` 推导七处中心位置。室内原发光裸长条替换为共享扫描钢壳与薄扩散面，商铺两个原轨道的 24 个裸方块也改为带金属外壳的透光面；保留已有吊顶板、轨道、店面、装饰。
- 从实际 `geometry.slabs` 查询上方板底，增加 14 根细吊杆与对应顶面连接件。合计 59 个金属零件 + 31 个发光零件，1F 两个 MultiMesh 批次、不开投影、不新增碰撞；不是新建 90 个单独 MeshInstance3D。
- 原北廊、南廊、入口 3 个半径 15m 的 Omni 改为灯具下方的 6.2m 朝下 Spot；原其余 41 个 Omni 的位置、能量、色温、半径完全保留（包括中庭补光及其他楼层）。四角店每店一个柔和局部 Spot，轨道的六个发光零件仅作发光外观，不逐个增加动态灯。人工灯总节点 44→48（41 Omni + 7 Spot），仍全部无阴影；方向与有限范围减少这七灯的无谓上方/远处覆盖，Spot 数值范围达不到 B1 地面。**不是全地图串光已解决，也不是已经提高 FPS。**
- 商场原日夜背景、环境光、太阳和 GraphicsSettings 均不变，M1 探针不增；无新贴图/资产下载、无每帧脚本、无新增 SubViewport。旧灯具路径在 `CQB_MALL_M1_LIGHTING=1` 可保留 M1 材质而回退照明；`CQB_MALL_LEGACY_LOOK=1` 仍回退整体。无 dress_map 时不启用 M2 灯具。
- 原结构楼板/墙体/门/窗坐标和碰撞不改，不更动导航、角色、任务、存档。只替换天花板的非碰撞发光装饰，地面保持 M1。

### M2 验证

Godot 4.7.2.stable.official.ed1daf0bf，隔离工程使用当前私有仓库的真实 geometry/level/retail/相关 GDScript，24 张纹理从本 PR 下载并与 manifest SHA-256 全部一致；导入退出 0、无脚本错误。未运行真实主游戏（完整 Git HTTPS checkout 仍缺凭证），亦未实测 Forward+ 画面或 FPS。

- `MALL_FIXTURE_CONTRACT checks=139 failures=0`：41 个保留灯逐项一致、7 个新灯与实际房间中心匹配、向下 6.2m、全部无阴影、7 套扩散面与灯配对、14 吊杆贴合实际板底、59+31 个实例的两个批次、无碰撞形状/对象、M1 回退。
- 初次测试 7 个扩散面配对断言失败；定位发现 dummy renderer 返回单位矩阵和空缓冲（而非创建时的真实实例数据）。重构成 CPU `fitting_parts` 作为唯一批次输入，在 headless 比较实际输入矩阵并显式标记渲染缓冲不可用；若真实渲染器提供缓冲，测试额外比对全部上传矩阵。后续加上吊杆与板底检查得到 139/139。
- M1 复跑 `MALL_PBR_CONTRACT checks=79 failures=0`（新增实际 CPU 分批输入矩阵检查），结构 352/141/78/6/8、24 纹理、4 探针、样板 39→39 批、127 几何记录。这里也明确 headless 不验证 GPU 实例矩阵。
- 实机前不得宣称 1F 地面亮度均匀、实际材质色彩、串光完全消除、减少帧时间或显存。建议按相同图形设置对照旧外观、M1、M2 三组。若边缘偏暗，不用增加大量投影灯，而先在真实画面中调整局部光源和材质曝光。

```powershell
godot --headless --path . --script res://tests/mall_reset/fixture_lighting_contract.gd
godot --headless --path . --script res://tests/mall_reset/pbr_material_contract.gd
```

## 后续阶段（持续在同一 PR）

1. M2 先实施 1F 北廊/南廊、入口与四角店局部灯具（上述候选）；中庭保留原补光，其他楼层暂未改。根据真实画面及性能确认是否扩大覆盖。
2. M3 商场的实际硬件帧时间/视觉对照与性能优化：同机、同路线、同分辨率对比 legacy 与 PBR；记录 p50/p95/p99、draw call、材质/纹理数量和实际视觉证据。不以 headless 或离线渲染代替。
3. 商场效果成熟后才逐图推广到用户其他地图；复用材质库，不为每图重复 24 张贴图。先保证材质、照明、结构美术可信，角色动画/物理表现使用实验室已验证候选独立接入，不改变实际玩法判定。

回退：从同一 PR 分支运行 legacy 环境变量，或切回 main；不新增 PR、不覆盖原历史评测。
