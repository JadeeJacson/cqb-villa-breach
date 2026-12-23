# 别墅庭园：叶尖在风里弯，树枝不摇

走近别墅庭园的两棵原有盆栽树，观察枝端：先是深浅两层叶片沿风向弯下，接着逐渐回摆。相邻的树不是同步摆钟。每棵树有 196 片叶，叶柄连住原来的位置，枝干、土和花盆都不随风平移。这个变化不涉及室内盆栽、庭院地形、碰撞或游戏规则。

![整棵庭园树和相同机位下的静止、顺风、回摆叶尖；Godot 实际姿态的 CPU 摄影棚对照](garden-canopy-preview.jpg)

**怎么看图：** 三张局部是同一片真实叶尖，机位、焦距、灯光、颜色均不变。金色标记指向当前尖端，灰色刻度保留静止时的横坐标。照片中的叶片没有人为挪动或重绘。取样点分别为静止、8.1 秒和 11 秒；它们不是按固定帧率播放的一段录像。

## 风吹的是叶片，不是整棵树

- 用原有叶脉 UV 和连通三角形识别 130 片深叶、66 片浅叶。每片的 25 个导入顶点与 28 个有效三角形不变。两个重合的根部顶点钉在原位，沿真实中脉逐渐加大弯曲，连同法线、切线一起变换。叶面朝向不同，迎风程度也不同。
- 引擎只为深浅两批叶面混合四种预先制作的风向形态，不逐帧循环 392 片叶或分配几何。两棵树各自转回本地坐标；慢风中叠加较轻的侧风。9 米开始淡出，13 米外直接换回原始静态网格及其简化阴影模型。近处采用真正变形的表面投影，不拿静态影子冒充。没有活动相机，或从一开始就选择静止菜单时，不加载变形资源。
- 菜单背景也使用这套原有庭园资产。切到“静止”或“减少界面动效”会冻结当前姿态；重新打开后接着先前时间播放。界面动效开关不改变正式别墅中的风。

## 原生测量与开销

两个相反的风位下，单组叶尖平均移动 **11.24–16.15 毫米**，所有取样中最大的单尖位移 **31.76 毫米**，根部位移为零。两种原有颜色、叶脉/粗糙度/法线与 UV 保留；三种非叶面表面的全部属性、原节点变换及八份实际纹理图像不变。单棵树仍是 **5 个网格、6,540 个三角形**。暗叶和浅叶的原生 LOD 仍有 1,820 和 924 个三角形，索引字节与切换阈值逐项匹配。

初版在玩家第一次靠近时现场构建形态，云端无窗口专项曾耗时 16–38 毫秒。最终版改为两个预烘焙的压缩 Godot 资源，合计 **470,231 字节**，不会嵌入原贴图或材质。两次专项中首次近距离切换约 **1.7–1.9 毫秒**；静止/远景不触发该读取。四个形态的顶点、法线与切线理论展开量合计 784,000 字节，按两种表面共享，不按树复制。这不是 GPU 显存占用或 Windows 帧率测试；近处变形与完整叶片阴影有额外成本。

## 复验

Godot 4.7.2 在实际别墅和菜单两条装配路径测量：含三次原生 GLB 导出 **101/101**；全新重建八个形态并比较已提交资源 **18/18**。独立程序读入实际 GLB，连通性、重合的叶柄、尖端、边长、材质、贴图、UV 与非叶面属性等 **92/92**（含与上阶段静止整棵树逐字节一致）。最大抽样边长变化 4.36%；叶片有弯曲，并非整片刚体旋转。

十套相关原生回归 **529/529**，零引擎错误；警告为既有嵌套测试工程导入提示，以及测试刻意为空镜头时应触发的后备镜位提示。上图为真实引擎输出、同一机位的 Blender Cycles CPU 128 样本摄影棚，**不是 Windows 实机截图或 FPS 测试**。

```sh
python tests/run_regression.py --godot /path/to/godot --suites \
  garden_canopy garden_canopy_banks curtain_breeze villa_leaf_finish villa_gallery \
  villa_books villa_stone_finish menu_background backdrop_rest graphics_keyboard
# 创建 /absolute/canopy，再输出原生快照
godot --headless --path . res://tests/visuals/test_garden_canopy.tscn -- /absolute/canopy
python tools/art/check_garden_canopy_export.py /absolute/canopy
blender -b --python-exit-code 1 --python tools/art/render_garden_canopy.py -- /absolute/canopy /absolute/renders
python tools/art/compose_garden_canopy_plate.py /absolute/canopy /absolute/renders /absolute/plate.jpg
# 修改作者叶形后再重建两份 .res（先完成项目导入）：
godot --headless --path . --script res://tools/art/bake_garden_canopy.gd
```

参考：[Godot ArrayMesh：变形目标和 LOD 索引](https://docs.godotengine.org/en/stable/classes/class_arraymesh.html)、[MeshInstance3D：烘焙当前形态混合](https://docs.godotengine.org/en/stable/classes/class_meshinstance3d.html)、[自动网格 LOD 与切换方式](https://docs.godotengine.org/en/stable/tutorials/3d/mesh_lod.html)。庭园树表面的制作见[叶脉与材质](villa-leaf-finish.md)。
