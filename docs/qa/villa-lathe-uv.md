# 别墅家具：修复圆台面和车削件的纹理坐标

![实际别墅咖啡桌、圆边桌、布罩落地灯的同机位对照](villa-lathe-uv-materials.jpg)

这里是别墅正式摆放的三款资产，各一处实例：咖啡桌的两只木底座、圆边桌的木柱和石面、布罩落地灯。原材质仍使用项目既有的真实 PBR 木纹、布料，以及先前制作的磨光石灰岩。修复后圆台面不再把石纹沿径向拉成细线；木底座和灯罩的周向接缝恢复正常的局部纹理采样。真实材质低对比，普通机位的改前后差异较细微，并非整件家具重建。

![仅供UV诊断的格子纹理，对照旧圆桌顶面和接缝的拉伸与新网格的连续采样](villa-lathe-uv-diagnostic.jpg)

第二图只是把目标网格在离线摄影棚中临时换成等分格纹，便于辨别 UV 插值；**格纹不是游戏素材**，未保存到资产。两组图均由同一版本 Godot 实际导入原模型、应用生产材质和导出，再用 Blender Cycles CPU 固定摄影机、灯光和种子渲染；不是 Windows 实机截图或帧率测试。

## 根因与修复

原车削建模把圆顶/底面所有顶点的 V 坐标都设成同一高度，导致整张平面纹理塌成一条横线；在圆周最后一个扇区又让 U 从接近 1 直接跳回 0（在 GPU 插值的三角形内部扫过整张贴图）。局部修正为按原有米制比例平面投影的顶/底盖、跨缝时保持 U 连续为 1；只在需要分开纹理坐标处拆顶点。

| 正式部件 | 原退化 UV 三角面 | 原跨缝拉伸三角面 |
| --- | ---: | ---: |
| 咖啡桌木底座 | 104 | 12 |
| 圆边桌木柱 | 60 | 8 |
| 圆边桌石面 | 76 | 6 |
| 布罩落地灯 | 0 | 12 |
| 总计 | **240** | **38** |

新网格这两项均为 0；平面 UV 边长和原米制比例的 Godot 导入误差最多 0.0000372。三款 glTF 共 3868 个三角形，数量前后相同；索引展开后逐角 POSITION、NORMAL 的字节指纹完全相同。节点变换、材质、几何和未选中的 UV 均保持不变。共拆分 24 个顶点，三个文本 glTF 合计增加 1032 字节。未加纹理、着色器、灯光、碰撞或更改摆放。

直接后处理脚本先核对原 manifest 的文件长度及哈希，修复时保留所有非目标 buffer view，再更新三条资产指纹和独立处理记录；重复运行不会再改变文件。现行 Blender 作者脚本中的相应三族贴图车削件也修正了源 UV 算法，以便未来重新生成。此次只用 Blender 4.3.2 检查三种真实作者函数断面，没有把整个早期 Blender 4.5.4 资产库重新导出，亦没有修改手工或生成的 .blend 文件。原作者清单历史指纹保留，本次独立后处理有原资产和新资产的 SHA256。

## 验收

- 同一生产场景专项检查旧版 28 项中 10 项失败，新版 **28/28**。测试读取真实导入网格、现有生产摆放和共享材质。
- 完整工程官方 Godot 4.7.2 六套相关回归 **400/400**（含 153 编译探针），0 引擎错误；导入仅有嵌套测试工程的已知提示。
- **3/3** 离线资产测试核对旧逐角几何指纹、各材质及节点、未改的 UV、manifest、工具幂等性及拒绝非目标文件。三个作者函数断面的 Blender 小样 UV 检查通过。

```sh
python3 tools/art/repair_villa_lathe_uv.py
python3 tests/tools/test_villa_lathe_uv_asset.py
blender -b --python tools/art/check_villa_lathe_authoring_uv.py
python3 tests/run_regression.py --godot /path/to/godot --suites \
  villa_lathe_uv villa_stone_finish villa_dining_glaze villa_rug_finish curtain_breeze compile
# 先建立输出目录
godot --headless --path . res://tests/visuals/test_villa_lathe_uv.tscn -- /absolute/path/glbs
blender -b --python tools/art/render_villa_lathe_uv.py -- /absolute/path/glbs /absolute/path/jpgs
# 额外的格纹诊断（不保存游戏素材）
blender -b --python tools/art/render_villa_lathe_uv.py -- /absolute/path/glbs /absolute/path/checkers diagnostic
```

参考：[Khronos glTF 2.0 顶点属性与纹理采样规范](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html)、[Godot ArrayMesh](https://docs.godotengine.org/en/4.7/classes/class_arraymesh.html)。
