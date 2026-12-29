# 陶缸为什么发黑：纠正荷花缸的釉面外壳

同一件荷花缸，使用同一套蓝釉材质和纹理。左边多数区域近黑；右边可以看到釉色、腰腹上的高光与内侧缸口。**没有调亮灯光，也没有把材质改成双面。** 这次修的是实际参与渲染的三角面。

![真实道具的修复前后固定机位对照，旧版在左，新版在右](lotus-vessel-glaze-preview.jpg)

来自正式道具工厂 `Props.make("lotus_jar")`，固定同一个种子。两次都由 Godot 4.7.2 导出原生 GLB，再在相同的 Blender Cycles CPU（56 样本）、镜头、灯光和曝光下渲染。不是 Windows 游戏实机截图，不能用它推断帧率。

## 发现与修复

- 上一阶段在调植物的渲染中发现缸始终发黑。旧的 378 个缸体三角面中 **21 个面积为零，其余 357 个的正面绕序全部与顶点法线相反**。贴图 U 还走到了 1.05，比完整一圈多一个扇区；按位置焊接后有 19 条边只被一个面使用，34 条被两个以上的面使用。旧模型在缸口结束，没有真正的内壁。
- 此缸单独使用项目已有的正确旋转体生成方式，保留原有 20 扇区和所有外侧轮廓点。补上水面以下的简化内腔和底部，口沿用等权过渡法线。现在 **400 个有效三角面**，0 个退化面、0 个绕序相反面、0 个边界/重复连边，UV 只铺一圈。四个高度的水平截面均有分开的内、外表面。水下内腔是可见表面的几何近似，不是液体或器皿容量模拟。
- 整件道具从 974 变成 **996 面**，仍在目录的 1,000 面预算内。没有改变游戏物理、摆放、碰撞体、荷叶、花瓣或水位。独立工具从成对原生 GLB 读取并核对：**除缸体外的所有网格属性和索引、所有贴图图像、材质、节点层级/变换及碰撞数据不变**。没有增加材质、绘制节点或运行时动画。
- 原版专项 11 项有 5 项失败；新版本专项 16/16、含原生导出时 17/17。扩大检查覆盖了外侧各环轮廓点、四个截面、绕序、法线、UV 接缝、全道具预算，以及仍然存在的原水面和植物。测试导出与对照图使用的新 GLB SHA-256 完全相同。 完整工程 11 套相关回归 **583/583**，无引擎错误。

```sh
python tests/run_regression.py --godot /path/to/godot --suites \
  lotus_vessel lotus_jar planter_shell mug_handle villa_books steady_fixtures \
  prop_roughness prop_normals prop_mipmaps prop_cache compile
# 分别在父版本和本版本从正式工厂导出相同的道具。先建立输出目录。
# 父版本目录可使用 test_lotus_jar.tscn，本版使用 test_lotus_vessel.tscn。
godot --headless --path . res://tests/visuals/test_lotus_vessel.tscn -- /absolute/path/new/lotus.glb
python tools/art/check_lotus_vessel_export.py /absolute/path/old/lotus.glb /absolute/path/new/lotus.glb
blender -b --python tools/art/render_courtyard_lotus.py -- /absolute/path/new /absolute/path/images
```

参考：[Godot ArrayMesh 的顺时针正面绕序](https://docs.godotengine.org/en/stable/classes/class_arraymesh.html)、[Godot BaseMaterial3D 的剔除模式](https://docs.godotengine.org/en/stable/classes/class_basematerial3d.html)。在项目道具研究场 `res://scenes/prop_lab.tscn` 的中式庭院目录中查看荷花缸。
