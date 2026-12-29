# 人物小像：环绕时不会被摄影棚挡住

人物小像可以绕到角色背面。但上版用一块固定在世界坐标中的弧形摄影棚背景，按 **−** 拉远到 7 米再按 **D** 环绕半圈，摄影机就跑到背景墙外侧，角色完全消失。并不是模型或动画丢失。

![实际相机与实际模型的两组前后对照](portrait-orbit-preview.jpg)

现在摄影棚曲面仍是原来的几何和材质，只让这个装饰性背景按查看方位旋转到角色的另一侧。在最远与最高允许机位，背景依然在人物后方。地面接收角色阴影，但背景自身不再作为一块随摄影机移动的投影墙；三盏固定灯及三种布光的参数均不改。

仅影响独立的人物小像展厅。没有改角色蒙皮、动作、按键、相机参数、缩放范围、原技术查看器或游戏地图。视角复位及全身/近看面部往返仍保留原来的机位；没有增加场景节点、几何面数或新灯，也没有让观察目标跟踪任何其他角色。

## 当前可复现的证据

- 通过实际键盘事件，将真实展厅从默认 4 米距离拉远到 7 米、转到背面。
- 使用 Godot 4.7.2 的三角形线段相交检测，对 7 个真实骨骼位置取样；2、4、7 米距离 × 3 种俯仰 × 24 个方位，共 216 个全身状态，另加进入面部后的 24 个方位及默认、背面两个特殊机位。上版 **26 个全身状态**发生遮挡，1,550 条射线有 **189 条**先撞到背景。新版本同样 1,550 条中 **0 条**撞到背景；这些是采样结果，不是对连续空间或任意外部相机的无限保证。
- 独立解析 Godot 原生导出的模型、背景和实际镜头。两版冻结的人物 GLB 逐字节一致；逐一检测 **28,697 个**实际可见网格顶点，原背面机位全部被墙遮住，修复后全部无遮挡。正面两个版本均无遮挡；相机、三灯的 glTF 数据、影棚材质和网格原始数据均保持不变。独立验证 **18/18**。
- 原生专项带导出 **18 项，基线 3 项失败**；修复后 **18/18**，不带导出 **15/15**。完整工程十一套相关回归 **438/438**，运行器 **22/22**，无引擎错误或警告。
- 上图取原生中立人物、灯、摄影棚网格及相机，按导出时记录的摄影棚投影开关使用 Blender Cycles CPU 渲染；四张图统一 +1.5 EV 审阅曝光，没有补光或改变相机。非 Windows 实机，也不是引擎间像素一致证据。未宣称 GPU 性能改善。

## 复现

```sh
# 上下版本各自使用同一专项脚本导出到预先创建的绝对目录。
godot --headless --path . res://tests/visuals/test_portrait_orbit.tscn -- /absolute/after
python tools/art/check_portrait_orbit_export.py /absolute/before /absolute/after
blender -b --python-exit-code 1 --python tools/art/render_portrait_orbit.py -- /absolute/after /absolute/after
python tools/art/compose_portrait_orbit.py /absolute/before /absolute/after docs/qa/portrait-orbit-preview.jpg
python tests/run_regression.py --godot /path/to/godot --suites portrait_orbit portrait_studio_lights portrait_exhibit portrait_framing portrait_glance portrait_smile neutral_blink neutral_rest greeting_study interface_motion compile
```

参考：[Godot GeometryInstance3D 投影设置](https://docs.godotengine.org/en/stable/classes/class_geometryinstance3d.html)、[Godot Geometry3D 线段与三角形相交](https://docs.godotengine.org/en/stable/classes/class_geometry3d.html)、[Godot Camera3D](https://docs.godotengine.org/en/latest/classes/class_camera3d.html)。返回[人物小像](portrait-exhibit.md)。
