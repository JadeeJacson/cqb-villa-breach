# 别墅座椅：胡桃木圆杆的真实米制纹理

![两件原生座椅的实际胡桃木材质对照](villa-wood-rods-preview.jpg)

原项目的扶手椅木腿、扶手支柱，以及餐椅木腿、靠背支撑，直接保留了 Blender 创建圆柱时的默认 UV 图集。它将一整张纹理沿每根圆杆的周向铺一圈，且给端盖固定大小的图岛，不考虑实际直径。实际木纹和法线图因此在这些小型表面上被不合理地压缩，跟同一块胡桃木的大组件比例不一致。

复用原有缝线与图岛拓扑，将侧面 UV 缩放到圆杆的真实多边形周长和杆长，将端盖图岛缩放到真实圆半径。用固定的家具原型内坐标作纹理相位，避免多个圆腿全从同一个像素开始。原重复胡桃木 PBR 仍用原来的 **1.3 米纹理尺度**；未添加新的端面木纹材质。

![同一真实原生座椅的临时格纹诊断](villa-wood-rods-grid.jpg)

格纹图仅把原生导出木网格的显示材质临时替换为检查网格的离线纹理，不入游戏素材。未选中的木表面在两版保留原来的坐标，新的圆杆格纹与其相近，代替原来几乎成条纹的格纹。

| 真实家具原型 | 原圆杆数/三角面 | 旧 UV 面积密度比 | 新 Godot GLB 面积密度比 |
| --- | ---: | ---: | ---: |
| 扶手椅 | 6 / 360 | 13.283–185.322 | 0.969–1.028 |
| 餐椅 | 6 / 328 | 16.223–498.872 | 0.972–1.024 |
| 总计 | **12 / 688** | 全部超出合理区间 | **全部通过** |

面积密度比为 UV 三角面积 × 1.3² / 实际空间三角面积。独立核验还检查每个真实三角边，不仅检查面积：新版实际 Godot GLB 边长比范围 **0.9953–1.0066**（扶手椅实际最小 0.99526）。源 glTF 面积与边长比例均精确到 0.1% 内，原生导入因轻量网格压缩有细微量化误差。

在正式摆放中，以上原型分别有 1、6 件，共 **42 根原有木圆杆**（2328 个实际重复实例三角面）。修改只覆盖两个已固定原型的 760 个 UV 顶点记录；两份文本 glTF 的二进制缓冲长度与文件长度完全不变。所有原始顶点位置、法线、索引、节点/变换、材料槽和未选中坐标均逐字节保留。实际 Godot GLB 的空间顶点和索引也完全相同，两件模型的所有原生 PBR 图像数据与采样器完全相同；未选中切线字节完全等同，原生法线分量最大差 0.000119、未选中 UV 分量最大差 0.000030（原生切线帧量化）。不改布艺、家具布局、其他 UV 修复、灯光、物理或交互。

检查过程中还发现咖啡桌装饰细木条被底座包在里面，单改 UV 在原模型上不可见；因此未将咖啡桌计入本阶段，不保留任何该资产的修改。

## 验证

- Godot 4.7.2 的实际导入模型及正式共享材质专项：旧版 **16/18**，两件家具各一项失败；新版 **18/18**。不导出运行 **16/16**。
- 双版本原始 glTF 和实际 Godot GLB 独立解析 **38/38**；真实 Blender 作者函数重建 12 根原装饰圆杆 **688/688** 个三角面通过，非目标作者夹具保留原 UV。完整别墅资源验证 31/31，离线资源测试 30/30。未进行依赖外部纹理库的全别墅 Blender 重建。
- 十套相关既有工程回归 **536/536**，0 引擎错误或回归警告；上一阶段弯木靠背独立专项 **12/12**。广域回归运行器未改。预导入只出现既有嵌套工程提示。
- 对照图片由对应的真实 Godot 原生资产导出，Blender Cycles CPU 40 样本，同相机、灯光、种子和材质，非 Windows 实时截图；未测真实显卡帧率。

## 复验

```sh
python tools/art/villa_wood_rod_uv.py
python tools/validate_villa_art.py
python tests/tools/test_villa_assets.py
blender -b --python-exit-code 1 --python tools/art/check_villa_wood_rod_authoring.py
# 两版各保存原始两份 glTF 与 manifest.json，预建输出目录并从对应版本导出
godot --headless --editor --path . --import --quit
godot --headless --path . res://tests/visuals/test_villa_wood_rods.tscn -- /absolute/after
python tools/art/check_villa_wood_rod_export.py /absolute/before /absolute/after
blender -b --python-exit-code 1 --python tools/art/render_villa_wood_rod_uv.py -- /absolute/after /absolute/after
python tools/art/compose_villa_wood_rod_uv.py /absolute/before /absolute/after docs/qa
python tests/run_regression.py --godot /path/to/godot --suites villa_lathe_uv villa_floor_charts villa_stone_finish villa_dining_glaze villa_rug_finish villa_books villa_gallery villa_leaf_finish villa_tide_vessel compile
```

参考：[Blender UV 圆柱投影](https://docs.blender.org/manual/en/latest/modeling/meshes/editing/uv.html)、[Khronos glTF 2.0 材质与纹理坐标规范](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html)。现有原作者和 PBR 来源记录保留，没有下载、引入新家具或其他素材。相关：[弯木靠背 UV](villa-bentwood-uv.md)、[圆形家具车削件 UV](villa-lathe-uv.md)。
