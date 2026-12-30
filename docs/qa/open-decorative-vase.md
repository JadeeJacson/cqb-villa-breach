# 蓝灰描金花瓶：真正的开口与原本应有的釉光

旧陶瓷花瓶已选用蓝灰釉料和金属描边，但瓶身 342 个三角面里，304 个非退化面的正面方向与其光照法线相反，另有 38 个退化面。瓶口被封成向下斜的实心盖片。在完全相同的灯光中，它看起来是黑壳，俯看也不像空瓶。

![相同默认种子与实际材质；左原版、右修复。上排同机位看瓶身，下排同机位看瓶口。Godot 实际工厂 GLB、同一工作室照明的 Blender Cycles CPU 渲染，并非游戏截图。](open-vase-preview.jpg)

- 保留原瓶身的全部外轮廓环、最大半径、底部锚点和高度比例，沿瓶口过渡到真实内颈、内壁和内底。现在完整陶瓷壳所有有效三角面朝向正确，焊合边闭合。对默认 30 厘米规格从上方实际发射射线，首交点深至距底约 14.15 毫米的位置，原来是在约 286.3 毫米高的盖片上。原生径向截面验证 30 厘米、22 厘米两种尺寸的最小采样壁厚分别约 7.85 毫米、5.76 毫米。
- 使用实际子午线长度除以最大外圆周作釉面 V 坐标，一周 U 不重复经过多余扇区。原金属描边改为与陶瓷真实口沿相接的环，仍用原始金色金属材质；多个方位的原生径向求交验证两件网格实际相嵌而金属条外侧仍然可见。
- 默认整个花瓶由 694 面增至 **756 面**，仍低于目录原有的 800 面预算。原两件绘制节点、原蓝灰釉料、原色参数和原金色保留，未增加灯、碰撞或改动原本使用此小花瓶的厨房岛位置。未据此声称提高 FPS。

## 验证与复现

官方 Godot 4.7.2、相关父提交 Git blob 核验的隔离道具工程，原生真实工厂检查两种尺寸。旧版可运行 22 项，11 项失败；新版扩展 **23/23**，包含厨房岛原调用中的 22 厘米版检查和默认规格导出。七个相关原有专项 **433/433**（盘子 36、书本 119、陶杯 42、收音机 60、粗糙度 23、牌面 33、报刊架 120），通过的运行无引擎错误。没有完整游戏、实时 GPU 或 Windows 实机验收。

```sh
# 从父版和当前版以相同默认种子分别导出 /tmp/parent.glb 和 /tmp/current.glb。
godot --headless --audio-driver Dummy --path . --script res://tests/props/test_open_decorative_vase.gd -- /tmp/current.glb
blender -b -noaudio --python-exit-code 1 --python tools/art/render_open_vase.py -- /tmp /tmp/vase-review
```

参考 [Godot SurfaceTool 的正面绕序](https://docs.godotengine.org/en/stable/classes/class_surfacetool.html) 与 [Geometry3D 的三角面求交](https://docs.godotengine.org/en/stable/classes/class_geometry3d.html)。
