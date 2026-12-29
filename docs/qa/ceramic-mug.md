# 陶瓷杯：接上悬空的把手，让杯身吃到外侧的光

| 旧成品 | 修复后 |
| --- | --- |
| ![旧陶瓷杯的把手和杯壁之间有明显间隙，杯体异常发黑](ceramic-mug-before.jpg) | ![接合后的整只陶瓷杯，外侧釉面与把手受光一致，杯口釉线连续](ceramic-mug-after.jpg) |

两张图都来自实际的 `mug_ceramic` 工厂：用 Godot 输出四个原生部件和它们的材质，再用相同机位、尺度、灯光及种子在 Blender Cycles CPU 渲染。没有用不同的材质给右图补光。这是离线外观对照，不是 Windows 实机截图。

- 旧把手上下两段离杯壁最近仍有 **13.26 / 14.49 毫米**（沿杯壁横向量取）。新把手两个开口环的所有顶点都埋在真正的陶瓷壁内：距外表面最少 1.48 毫米，距内腔最少 1.21 毫米，不会在杯内露头。中段仍有 **26.47 毫米**的可见净空。截面由四边开缝改为七边闭合，并沿管身平滑法线。
- 用几何单独核对发黑原因：原杯体 168 个非退化三角面全与其外侧着色法线的正面方向相反，另有 24 个退化面。现在 196 个杯体三角面全部吻合，无退化面或重复的绕圈扇区；蓝灰釉边也跟随杯体同一组角向采样，不再断断续续地穿进杯壁。
- 仍是四个渲染部件、同一份杯身/把手釉料，不增碰撞、灯光或贴图。成品 **504 个三角面**，低于目录原有的 520 面预算。餐桌上的两只杯、客房服务托盘和商场餐饮区桌上的杯子都复用了该成品。几何工厂的修正是显式选项：未选择的其他车削/扫掠成品保留原输出。

## 复验

```sh
python3 tests/run_regression.py --godot /path/to/godot --suites mug_handle plant_wind_settle leaf_silhouette prop_mipmaps prop_normals prop_roughness prop_cache
```

专项测试通过两种材质种子在**真实杯壁三角形**上求交测量连接；检查网格边界环、留空、朝向、釉边角度及材质连续性，另实例化三个完整的家具/道具组合检查总共四只嵌入其中的杯子。专项从旧版 42 项中 14 项失败变为 **42/42**。云端使用按 Git 指纹核对的生产道具源码子集与官方 Godot 4.7.2，七个相关测试套件共 **289/289**，不代表完整关卡游玩。三个用默认参数生成的车削/扫掠对照样品在同一版本引擎中的网格数组前后逐字节一致。

可选导出（绝对输出路径），用于重现固定机位对照：

```sh
CQB_MUG_EXPORT_PATH=/absolute/path/mug.glb godot --headless --path . -s tests/props/test_mug_handle.gd
blender -b --python tools/art/render_ceramic_mug.py -- /absolute/path/mug.glb /absolute/path/mug.jpg
```

参考：[Godot 4.7 的 ArrayMesh 与正面绕序](https://docs.godotengine.org/en/4.7/classes/class_arraymesh.html)、[Godot Geometry3D 三角形求交](https://docs.godotengine.org/en/4.7/classes/class_geometry3d.html#class-geometry3d-method-ray-intersects-triangle)。
