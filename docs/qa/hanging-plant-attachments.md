# 垂吊绿植：绳子接住陶盆，藤叶不再悬空

原吊盆的三根绳在盆内空中就结束，端点距实际陶瓷唇口最近的径向边界仍有约 **28.43 毫米**。几根藤又从盆底外侧凭空开始；叶片使用另一条线性算出的路径，与真实弯藤偏离，实际可见叶柄根部最远相差 **16.42 毫米**。

![默认种子、同一机位和布光下的原版（左）与修复后（右）；上为吊盆远景、下为盆口近景。在真实 Godot 工厂导出 GLB 后用 Blender CPU 渲染，并非游戏截图。](hanging-attachments-preview.jpg)

- 三根吊绳终点中心现在位于实际唇口截面的固体中，距内外边界最小约 **1.139 毫米**。每根藤真正从原土盘发出，弯过盆口，再沿原来下垂的三点路径。对盆口和沿盆壁向下的实际三角面作独立径向求交。
- 每根藤的四片叶沿生成网格所用的同一段曲线定位。真实输出的横断面中心逐段核对；叶片 UV=(.5,0) 处可见基部与藤中心的间隙不超过 **0.501 毫米**，包括近处起风和远处回到静止姿势。保留原叶片数量、形状、寸法、纹理和风的转轴规则。
- 吊绳、藤茎的圆截面从缺少一侧的旧开口管变为有外向平滑法线的闭合侧面，藤的可见末尾封住，埋入陶瓷/土中的端头无需额外盖面。默认 6 根藤的实际整件三角面数从 1,116 增至 1,338，仍低于原 1,350 面预算。盆、土、原有美术材质与碰撞不变；没有新增灯或模拟物理绳索，也没有测量整体帧率。

## 核验

官方 Godot 4.7.2，按父提交 Git blob 核对实际植物工厂和材料依赖的独立道具夹具。专项同样 29 项，父版 18 项失败，新版 **29/29**（含 GLB 导出）。核验两种种子、两种悬吊长度以及 5、6 根藤原型，实际环中心、圆截面闭合边和朝外法线、原土与盆口、远近风姿态及叶形 alpha 均参与检查。四个原有相关专项 **198/198**（停风 72、盆壳 80、叶形 23、粗糙度 23），通过时无引擎错误。

原来通用五种植物的远距套件需要本简化夹具未配置的 AudioManager，未计入通过数量。本次专项已独立直接运行吊盆的真实近距离风和远距离复原；没有进行整栋场景、Windows 或 GPU 实机验证。

```sh
# 从父版和当前版分别以同一默认种子导出 parent.glb / current.glb。
godot --headless --audio-driver Dummy --path . --script res://tests/props/test_hanging_attachments.gd -- /tmp/current.glb
blender -b -noaudio --python-exit-code 1 --python tools/art/render_hanging_attachments.py -- /tmp /tmp/hanging-comparison
```

参考 [Godot SurfaceTool 的网格构建与绕序](https://docs.godotengine.org/en/stable/classes/class_surfacetool.html) 和 [Geometry3D 的三角面求交、线段最近点](https://docs.godotengine.org/en/stable/classes/class_geometry3d.html)。
