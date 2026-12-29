# 别墅地面：木纹与石砖连续铺装

上版七块地板各自从局部模型中心开始铺贴。走过同一地面材质的房间边界时，原木纹或石砖缝突然错位；一块平直地面的顶点法线还被侧壁的平滑法线拖偏，造成不必要的灯光明暗分界。这与真正的石材/木材交界不同。

![真实房间地板几何与材质对照，黄色三角只标示几何拼接位置](villa-floor-charts-preview.jpg)

将七块原有地板按三个实际铺装基准连续排版：保留客厅、玄关、上层画廊各自原来的起点，其相连同材质地板延用一个坐标系。不改原 PBR 图像，不统一原本不同的木材和石材。仅将七块水平顶面法线扶正，侧壁和底面的 UV、原法线照旧。

| 同材质拼接 | 上版相位错位（单位：一张循环纹理） | 修复后独立导出测量 |
| --- | ---: | ---: |
| 客厅 / 餐厅 | 0.244092 | 0.000038 |
| 玄关 / 下层画廊 | 0.464567 | 0.000016 |
| 下层画廊 / 相邻地面 | 0.406260 | 0.000007 |
| 楼上画廊 / 相邻地面 | 0.406250 | 0.000007 |

上版实际水平顶面法线最多偏离垂直方向 **7.7053°**；现在全部为水平面的正确法线。Godot 原生导出仍保留压缩后的少量量化误差，非顶面 UV 的最大差约 0.0000836 循环；原始 glTF 的非顶面 UV、法线和其余二进制全部未改变。

## 证据与成本

- 只改变原七块地板共 28 个独立顶面顶点的 UV／法线字段，同时更新 Blender 源生成器、原资源清单的对应文件哈希。**7 个原网格、84 个三角面、2 个原共享材质、6 张原生导出 PBR 图像**不变，没有新增绘制面、贴图或逐帧逻辑。所有索引、实际位置、变换与原材质逐项一致；未改关卡配置、家具、物理形状、灯位或交互。
- 同一原生专项含导出 49 项，上版 **15 项失败**，新版 **49/49**；不导出 **48/48**。独立解析原始 glTF 及两份 Godot GLB **86/86**。真实 Blender 4.3.2 作者生成函数对七块地板的全体 357 项检查通过，确认不是只修运行时、不修再生成的源。未进行需要外部完整纹理缓存的全场景 Blender 重建。
- 资源校验器原来遗漏了已经被源生成器与清单采用的布艺垫子作者脚本，导致严格检查拒绝整个清单；将该必需依赖加入精确覆盖集合（不放松哈希检查）。完整资源 31 项校验通过，资源检查单元测试 30/30，运行器单元测试 22/22。
- 十一套相关 Godot 4.7.2 回归 **559/559**，没有引擎错误，一条由菜单夹具故意使用空场景触发的已知机位回退提示。编辑器预导入仍有原嵌套测试工程提示。未测 Windows、整关 GPU 开销或帧率。
- 对照取实际家具别墅布景中七块地板的原生 GLB（只导出地板以看清接线），每组在同一物理拼接处使用完全相同的正交摄影机、环境与灯光，用 Blender Cycles CPU 36 样本渲染。不是替换纹理做的二维示意，也不是游戏实时截图。

## 复现

```sh
# 旧版精确资源可用的窄修复工具；新版重复运行只检查已修复。
python tools/art/repair_villa_floor_charts.py
python tools/validate_villa_art.py
blender -b --python-exit-code 1 --python tools/art/check_villa_floor_authoring.py
# 先导入再运行实际装配专项；上下版各自导出到预建目录，并各保存原始 surfaces.gltf。
godot --headless --editor --path . --import --quit
godot --headless --path . res://tests/visuals/test_villa_floor_charts.tscn -- /absolute/after
python tools/art/check_villa_floor_charts_export.py /absolute/before /absolute/after
blender -b --python-exit-code 1 --python tools/art/render_villa_floor_charts.py -- /absolute/after /absolute/after
python tools/art/compose_villa_floor_charts.py /absolute/before /absolute/after docs/qa/villa-floor-charts-preview.jpg
python tests/run_regression.py --godot /path/to/godot --suites villa_floor_charts villa_stone_finish villa_lathe_uv villa_gallery villa_tide_vessel villa_books villa_leaf_finish villa_rug_finish villa_dining_glaze menu_background compile
```

参考：[Godot StandardMaterial3D 纹理 UV 与重复](https://docs.godotengine.org/en/latest/tutorials/3d/standard_material_3d.html)，[Blender Mesh API 的自定义分裂法线](https://docs.blender.org/api/current/bpy.types.Mesh.html#bpy.types.Mesh.normals_split_custom_set)。此前[磨光石台面修订](villa-honed-stone.md)未改动。
