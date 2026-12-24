# 阔叶盆栽：最高的叶片也长在主干上

橡皮树类型的道具原来主干只长到 0.70 米，但默认 13 根叶柄仍按高度向上分布。实际旧版最上方枝条的根部距发射出的木质主干中心线约 **175.27 毫米**，悬在树冠中，较低枝条也可能偏到主干外面。

![同种子、同光照下的实际阔叶盆栽：左父版、右改后；上方全株，下方树冠近景。Godot 原生 GLB 导出，Blender CPU 渲染，并非游戏截图。](broadleaf-trunk-preview.jpg)

- 原下半部 S 形木干保留，默认 13 叶的主干延伸到 0.9043 米，主干半径由盆土中的 24 毫米逐渐收至树冠端的 9 毫米。每一个枝条从同一条实际主干曲线取根部，依据所在截面的实际渐细半径决定入木深度和方位，根部中心到主干中心线最大不足 **10.0 毫米**，给原 6 毫米枝条半径留出接合空间。
- 每片叶原有的尖端位置、转轴、大小和材料不变；重新连接从主干到原叶柄位置的枝条。静态、近距离晃动与远距离复原都用原有风件。真实木干与枝条的圆截面完整闭合，主干末端封住。复用上一阶段测试过的局部植物管生成器，并把截面参考轴投影到实际空间切线的法平面。
- 默认实际面数 **932→1,012**，仍低于原目录 1,140 面预算；较少叶片的 7 叶实样为 730 面。未改变其它盆栽的美术布置、本模型盆和土、叶片纹理、物理或游戏规则。没有以三角面数量推断 FPS。

## 复核

官方 Godot 4.7.2、父提交相关 Git blob 核对的独立原生植物夹具。专项原版 **17/25**，修复后 **25/25**（含原生导出）。从实际生成的三角面恢复主干与枝条各截面的中心，确认焊合边、朝外法线和端盖、最高枝条根部、渐细半径、原叶片位置、风姿态以及距离复原。两种实际叶数和种子均通过。五个原有相关专项 **226/226**（停风 72、盆壳 80、叶形 23、粗糙度 23、上一步吊盆专项 28），均无引擎错误。原通用远距全套场景在简化夹具未配置 AudioManager，因此没有把它算成通过；直接验证了本成品的实际近远风姿态。未进行完整游戏、GPU 或 Windows 验收。

```sh
# 从父版和本版分别用同一默认种子导出 /tmp/parent.glb 和 /tmp/current.glb
godot --headless --audio-driver Dummy --path . --script res://tests/props/test_broadleaf_trunk.gd -- /tmp/current.glb
blender -b -noaudio --python-exit-code 1 --python tools/art/render_broadleaf_trunk.py -- /tmp /tmp/broadleaf-review
```

参考 [Godot Geometry3D 的线段最近点](https://docs.godotengine.org/en/stable/classes/class_geometry3d.html)、[SurfaceTool](https://docs.godotengine.org/en/stable/classes/class_surfacetool.html) 的正面绕序。
