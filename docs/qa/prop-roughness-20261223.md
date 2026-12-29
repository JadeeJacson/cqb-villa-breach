# 环境材质：不要把不透明通道当成粗糙度

画布、油漆墙、屋瓦等 16 个材质入口（15 种织样/表面生成器，另有灯罩复用布纹）生成的粗糙度贴图是普通灰阶：值写在 RGB，alpha 固定为 1。但旧材质始终抽取 alpha，因此都成了最大粗糙度。现在灰阶图明确读取红通道；把磨损、釉面等变化写在 alpha 的贴图仍按原通道读取。改的是材质属性，不重生成贴图，不使玩家原有磁盘缓存失效。

| 真实工厂、材质实际选中的采样值 | 修改前 | 修改后 |
|---|---:|---:|
| 画布 | 1.000 | 0.549 |
| 油漆墙 | 1.000 | 0.800 |
| 屋瓦 | 1.000 | 0.776 |
| 置物孔板 | 1.000 | 0.718 |

![用同一原始画框和相同灯光制作的离线材质对照](prop-roughness-preview.jpg)

图中画框与山水画来自项目真实的 `paint_landscape` 工厂，Godot 4.7.2 导出原几何和贴图后用 Blender 4.3.2 Cycles CPU 复照。两张图使用同一摄影机、灯位、采样、贴图和网格；画布粗糙度取上表中实测的前后值。注意右上方的反光，不是重新绘制了画面。此图展示材质差异，不是 Windows/Godot 实机观感或反射帧率验收。

参考 [Godot BaseMaterial3D.roughness_texture_channel](https://docs.godotengine.org/en/stable/classes/class_basematerial3d.html#class-basematerial3d-property-roughness-texture-channel)：采样值取决于材质选择哪个通道，而不是源图中是否有某个数字。

复验：`python tests/run_regression.py --godot <Godot-4.7.2> --suites prop_roughness`。真实工程 headless 对 16 种使用入口取样，另测 4 项有变化的材质和磁盘缓存读回等。旧版 23 项中 17 项失败；修改后 23/23。同期角色布料 15/15、挂钟 12/12、编译 153/153、全局 UI 46/46；暖导入和各套件零错误/警告。
