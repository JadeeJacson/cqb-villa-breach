# 别墅客厅：固定上沿、轻摆下沿的窗帘

这组原本静止的窗帘有真正的褶皱网格和亚麻材质，但没有形变。原导入模型分成布面、轨道、吊环，布面包含 1,425 顶点。给布面单独增加两个变形目标，四扇窗帘各有自己的柔风相位；顶部的固定位置不动，下垂布面越靠近下沿摆幅越大，整个周期约 8.5 秒，最大偏移 34.5 mm。周期和幅度是表现选择，不是流体或织物物理模拟。

![实际窗帘三个形变时刻的离线材质图，以及引擎输出的下沿曲线](curtain-breeze-preview.jpg)

- 保留原网格、褶皱、UV、纹理、共享亚麻材质、轨道和吊环；变形同时转换法线与切线，避免布纹高光只跟着原始面。
- 向内与向外形变资源只为这一种原导入网格构建一次，四个实例共用，运行中只写两个形变权重。没有逐帧在 GDScript 重建网格、增加物理体、修改碰撞或关卡布局。渲染包围盒覆盖摆幅。
- 接入真实客餐厅装配的菜单预览和场景世界入口。菜单选择静止时，这些窗帘也保持当前姿势；恢复后继续。这个菜单选择不影响正式场景里窗帘的动画。

技术依据：[Godot ArrayMesh 的 blend shapes](https://docs.godotengine.org/en/stable/classes/class_arraymesh.html) 和 [MeshInstance3D 的形变混合与导出](https://docs.godotengine.org/en/stable/classes/class_meshinstance3d.html)。保留原始 glTF 和美术清单文件；运行时派生形变，而非重写导入模型。

## 复验

```sh
python3 tests/run_regression.py --godot /path/to/godot --suites curtain_breeze menu_background
```

Godot 4.7.2。分别实际构建菜单预览、真实客餐厅场景，共八张布面，验证两个形变目标、同一共享网格、亚麻材质、默认姿态、顶端固定、法线、UV、三角索引、独立相位、轨道与吊环不动、菜单静止及恢复。用 Godot 自己的 `bake_mesh_from_current_blend_shape_mix()` 获取三种真实混合结果：最大偏移 0.034546 m，顶部顶点最大位移为零。原始程序没有形变资源，基础 13 项里 9 项失败；完整新版 120/120。

同一真实布面与金属配件由 Godot 导出，Blender Cycles CPU 固定棚灯和相机同时展示两个极端与静止下摆；底部折线从这三份实际顶点数据绘制。这里没有宣称实时游戏画质、GPU 性能或 Windows 实机观感已经验收。

后续修订：[窗帘在远处恢复原始 LOD 及专用投影网格](curtain-distance.md)，近处保持这里的原动画，菜单中途静止保留当时的褶皱。
