# 别墅餐椅：连续的弯木纹理

![六把餐椅使用的真实家具模型，正式木纹和诊断格纹的同机位对照](villa-bentwood-uv-preview.jpg)

别墅餐厅的六把现有餐椅共享同一弯曲胶合板靠背。原模型在加厚、倒角前，将整片靠背用单一平面投影铺纹。薄边几乎没有独立 UV 宽度，木纹和法线贴图被挤成狭长条；靠背平面在转弯处也有局部压缩。旧版真实网格的 864 个三角面中，116 个 UV 面积退化至近零，336 个低于物理面积参考的 35%。

按原椭圆弧长展开靠背，使用沿斜面的米制高度，再为薄边分配实际厚度方向的 UV。原胡桃木依然使用原来的 1.3 米重复尺度、颜色、粗糙度和法线图；不是新增一种覆盖原木纹的材质。前后宽面连续采样，薄边另有纹理图岛。实际材质上的改动较细微，主要位于弯边和窄倒角。格纹仅是离线查看 UV 质量的诊断纹理，没有进入正式资产。

| 每件原始靠背 | 上版 | 现在 |
| --- | ---: | ---: |
| 三角面 | 864 | 864 |
| 焊合后空间位置 | 434 | 434 |
| 退化 UV 三角面 | 116 | 0 |
| 面积密度比低于 0.35 的三角面 | 336 | 0 |
| 面积密度比范围（Godot GLB） | 0–1.413 | 0.529–1.332 |

面积密度比是 UV 三角面积 × 1.3² / 原三维三角面积，用于识别退化与过度压缩，不代表所有方向的确切拉伸。源资产修复后范围 0.528–1.306；Godot 导入的轻量网格压缩会有少量误差。六把正式摆放的共享椅背都使用此修复。整椅 **2384 个三角面、3 个网格、3 个材质、6 张实际原生 PBR 图像**不变。为薄边 UV 图岛拆分 128 个仅属性不同的顶点，原 glTF 各角的空间位置、法线、索引绕向及其他部件 UV 不变。原生 GLB 的对应有向三角面全部匹配；最大位置误差 0.01422 mm、法线分量 0.000187，其他木部件的 UV 分量误差 0.0000361。原模型只增约 5 KB，没有新增纹理或帧回调，也未改任何物理、灯光、交互、布局。

## 验证

- Godot 4.7.2 实际导入原生产家具与共享材质：旧版专项 **11/13**，新版 **13/13**；独立不导出运行 **12/12**。
- 两版原始 glTF 及实际 Godot GLB 独立解析对照 **27/27**，另由原 Blender 作者代码执行加厚、倒角、平滑法线和新 UV 过程，**864/864** 个真实生成面达到面积密度验收。没有进行依赖外部纹理库的全别墅重建。
- 完整别墅资产验证 31 件通过，离线通用验证 **30/30**；十套相关既有 Godot 回归 **536/536**，0 引擎错误、0 回归警告。编辑器预导入仍只有原有嵌套工程提示。广域回归运行器未更改。
- 对照图使用同一原生导出、相同相机/灯光/采样种子的 Blender Cycles CPU 48 样本渲染。非 Windows 实时截图，未测真实显卡帧率。

## 复现

```sh
python tools/art/villa_bentwood_uv.py
python tools/validate_villa_art.py
python tests/tools/test_villa_assets.py
blender -b --python-exit-code 1 --python tools/art/check_villa_bentwood_authoring.py
# 上下版本各保存原 dining_chair.gltf、manifest.json，并从对应工程导出 chair.glb：
godot --headless --editor --path . --import --quit
godot --headless --path . res://tests/visuals/test_villa_bentwood_uv.tscn -- /absolute/after
python tools/art/check_villa_bentwood_export.py /absolute/before /absolute/after
blender -b --python-exit-code 1 --python tools/art/render_villa_bentwood_uv.py -- /absolute/after /absolute/after
python tools/art/compose_villa_bentwood_uv.py /absolute/before /absolute/after docs/qa/villa-bentwood-uv-preview.jpg
python tests/run_regression.py --godot /path/to/godot --suites villa_lathe_uv villa_floor_charts villa_stone_finish villa_dining_glaze villa_rug_finish villa_books villa_gallery villa_leaf_finish villa_tide_vessel compile
```

参考：[Blender UV 展开与投影](https://docs.blender.org/manual/en/latest/modeling/meshes/editing/uv.html)、[Khronos glTF 2.0 顶点属性与纹理采样](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html)。全部模型和现有 PBR 来源记录保留，无外取新素材。此项与此前[家具车削件 UV 修正](villa-lathe-uv.md)互补。
