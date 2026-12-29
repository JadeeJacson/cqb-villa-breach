# 挂镜：让高光来自照明，不再用色条遮住银镜

原挂镜把一块覆盖全高约九成的自发光灰色长方形放在镜片前。它遮住了本该反光的一部分：移动光源后，灰条仍钉在左边。现在保留原银色金属镜面、原木框和种子，只用真实的平面中心及四块磨斜面表达玻璃边缘。未增加实时画面捕捉、探针、灯光、相机或游戏机制。

![左列原版，右列修复；上、下排移动同一个工作室柔光箱和扩散面。比较原版的固定灰条，区别于真正移动的反光。实际 Godot 道具 GLB 导出后在 Blender Cycles CPU 离线渲染，不是游戏截图。](beveled-mirror-preview.jpg)

- 原镜片背面与背衬相距 7 毫米，木框与背衬间隔 13 毫米。修复后保留靠墙面的锚点与外框轮廓，背衬前沿承接两者。磨斜面宽度参考原木框斜接的可见开口，横竖规格不会露出镜片边缘。
- 中心正面保持同一银色、金属度 1、粗糙度 0.025；四个带实际倾角的边缘沿不同方向反射已有照明。去掉额外贴片后，从 4 个网格、68 个三角面降到 3 个网格、62 个三角面；没有据此推断帧率变化。如果场景没有可供反射的照明或环境，未承诺镜中会出现房间。
- 官方 Godot 4.7.2、逐 Git blob 核对的独立真实道具工厂。默认 70×94、57×57、91×62 厘米三个规格，从正面发射几何射线检查实际最前面的材质、四侧法线、边缘与木框遮挡。专项原版 76 项中 36 项失败，当前 76/76（含实际 GLB 导出）；另有 8 个既有道具/材质专项 **372/372**。这不是全游戏、实时 GPU 或 Windows 测试。

```sh
# 把同一专项在父版和当前版分别运行，导出 parent.glb / current.glb。
godot --headless --audio-driver Dummy --path . --script res://tests/props/test_beveled_mirror.gd -- /tmp/current.glb
blender -b -noaudio --python-exit-code 1 --python tools/art/render_beveled_mirror.py -- /tmp /tmp/mirror-review
```

参考：[Godot 标准 3D 材质](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html)、[SurfaceTool 和逐顶点法线](https://docs.godotengine.org/en/stable/tutorials/3d/procedural_geometry/surfacetool.html)。
