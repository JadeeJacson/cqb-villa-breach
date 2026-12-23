# 肖像能轻轻笑一下了

**当前入口：** [主菜单 → 内容与实验室 → 人物 → 人物小像](portrait-exhibit.md)。展厅使用中文按钮；下面保留历史技术查看器的操作及验证证据。

在「内容与实验室 → 历史 → 人物 V2」进入 Character V2 查看器。按 **F** 切到肖像，然后按 **M** 或点击 **Smile once [M]**。嘴角向外、向上提，颊部随动，随后慢慢恢复；按 **V** 仍可眨眼。也可以先按 **N** 选自然站姿、按空格暂停身体，再单独观察脸。没有给正式关卡的人物添加自动表情或触发条件。

![同一头部的中性正面、轻笑和转侧镜头，下方为嘴唇局部](portrait-smile-preview.jpg)

图用 Godot 4.7.2 导出的实际头部和变形数据、原来的眼睛与眉毛，在固定 Blender Cycles CPU 灯光下渲染。不是游戏窗口截图。正面对照只改变形态权重；右上单独把相机转了 26°。没有替换贴图、隐藏嘴巴或拉动下颌骨。

## 表情如何保持连续

- 嘴唇与面部皮肤是两块不同材质的表面，但采用同一套连续位移。以 0.02 mm 为统计阈值，688 个皮肤顶点和 476 个嘴唇顶点发生位移，最大位移 **8.74 mm**。两面相接处 76 个不同位置（含重复索引共测 77 个顶点）没有开缝。
- 0.32 秒进入、0.48 秒停留、0.42 秒退出。重复触发不会打断一次微笑；中途退出肖像或跨过整段时间的一帧均恢复原来的头部资源。眼睑闭合和嘴角运动的主要顶点集合不重叠，即使微笑先结束，也会把正在进行的眨眼状态带回原头部。
- 没有改原始头部 glTF、动画库、骨架、权重或材质。查看器只在首次触发时为这张已知内容指纹的脸建立一个可复用的临时网格，其他角色实例保持原样。变形时同步调整法线和切线；原生回读的既有眨眼、绑定顶点、三角索引及 UV 都另有检查。
- 首版在颊部将最小三角面积变为原来的 67.4%。减轻 13% 后，最终两面中最小比例为 **71.4%**，最大为 **144.6%**，没有翻转三角面。这个范围描述几何变形，不是游戏帧率或真人表情捕捉精度。

## 验证

9 套相关 Godot 工程回归 **345/345**、无引擎错误；专项 **28/28**，连同实际原版与表情头部导出共 **30/30**。覆盖真实 M/Enter、禁用和退出、眨眼重叠、第二实例隔离、暂停时 164 个骨骼姿态不变，以及两个材质表面间连续性。另有 **39/39** 项独立 GLB 对比、14 项原始脸部资源回归和五张同条件 CPU 渲染。导出法线和切线按编解码误差比较，不宣称浮点字节全相同。

```sh
godot --path . res://scenes/labs/character_v2_lab.tscn
python tests/run_regression.py --godot /path/to/godot --suites portrait_smile neutral_blink portrait_framing greeting_study neutral_rest neutral_skin neutral_brow neutral_face_finish compile
python -m unittest discover -s tests/tools -p 'test_neutral*asset.py' -v
# 先建立绝对路径目录，会写出 neutral.glb 与 smile.glb
godot --headless --path . res://tests/visuals/test_portrait_smile.tscn -- /absolute/faces
python tools/art/check_portrait_smile_export.py /absolute/faces/neutral.glb /absolute/faces/smile.glb
blender -b --python-exit-code 1 --python tools/art/render_neutral_face.py -- /absolute/faces/smile.glb assets/characters/v2/parts/08_Equipment_BoneBound.gltf /absolute/smile.jpg portrait 1 0 PortraitSmile
```

参考：[Godot ArrayMesh：逐表面的形态数据](https://docs.godotengine.org/en/stable/classes/class_arraymesh.html)、[Godot MeshInstance3D：按实例设置形态权重](https://docs.godotengine.org/en/stable/classes/class_meshinstance3d.html)。
