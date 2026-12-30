# 报刊架：六摞折报真的摆在层板上，NEWS 牌不会悬空

报刊架已有三层斜板、每层两份折报。原版给单位盒的变换矩阵只写入一个非零列，另外两列为零；矩阵秩为 1、行列式为 0，因此那六件纸品虽然各自有网格和材质，却无法构成有面积的面。在 60 厘米窄款里，其原先的批次边界还伸出架侧。原 NEWS 印刷面也离顶部横杆约 7 厘米，中间没有连件。

![修复后的报刊架：两份纸叠在一层，三层共六份；顶部号牌有金属背板和居中支架。离线模型渲染，并非游戏截图。](newspaper-rack-preview.jpg)

- 使用三条独立的缩放轴：32 厘米宽（窄架自动内收）、24 厘米深，厚度保留原 18–29 毫米种子公式。沿层板本地坐标摆放，纸叠底面和板顶面的高度差为 0（原生测试容差 0.01 毫米），每层两个纸叠之间有真实间隙。
- 保持一批 MultiMesh、6 个实例和原纸张材质。60 厘米宽的实样中，纸张批次总宽从原 66 厘米内收到 51.68 厘米，仍保留原斜板的实际姿态。
- NEWS 印刷面原位置、尺寸、倾角及贴图完全不动；后面加一层 12 毫米厚的金属背板，用一根窄支架接到顶部横杆。没有动两侧框、三层板、原横杆、交互或碰撞。整件 152→176 个三角面，仍在原有 180 面预算以内。

## 验证与复现

官方 Godot 4.7.2，使用 Git 指纹核对的真实生产道具工厂及相关材质、几何代码，隔离道具工程中执行。针对 0.60、0.82、1.14 米三种宽度检查实例数、原材料、完整三轴、层板局部底面、边界、实际批次元数据、号牌支架连接等。原版共有 36 项适用检查，19 项失败（旧版不存在新增的独立姿态方法及支架，尚不能进一步查其内部尺寸）；新版展开后的独立专项含导出 **121/121**。已有牌面 **33/33**、粗糙度 **23/23**，均无引擎错误。

Godot 4.7.2 的无窗口虚拟渲染器不支持可靠地回读 MultiMesh GPU 实例变换。专项检查实际构造器传给 MultiMesh 的六个姿态以及构造器从它们计算并记录的合并边界，未声称核对 GPU 缓冲。图为真实道具工厂的普通部件及所用的六个批次姿态展平到普通网格后，Godot 原生导出 GLB，再用 Blender Cycles CPU 固定灯光渲染。没有进行完整关卡、实时显卡或 Windows 实机验收，也没有测帧率。

```sh
godot --headless --audio-driver Dummy --path . --script res://tests/props/test_newspaper_rack.gd -- /tmp/newspaper-rack.glb
godot --headless --audio-driver Dummy --path . --script res://tests/visuals/test_plate_legibility.gd
godot --headless --audio-driver Dummy --path . --script res://tests/visuals/test_prop_roughness.gd
blender -b -noaudio --python-exit-code 1 --python tools/art/render_newspaper_rack.py -- /tmp/newspaper-rack.glb /tmp/newspaper-rack.jpg
```

参考 [Godot Basis 三轴变换](https://docs.godotengine.org/en/stable/classes/class_basis.html) 和 [MultiMesh 实例](https://docs.godotengine.org/en/stable/classes/class_multimesh.html)。
