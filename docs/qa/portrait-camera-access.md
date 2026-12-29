# 人物小像：不用鼠标也能完整观察

原人物小像只能用鼠标拖动调整镜头高度，键盘 A/D 只有左右转向，缩放也只有快捷键，并没有六个可以逐一聚焦的相机按钮。对不用鼠标的观众而言，少了已有的观察高度自由度，其他镜头功能也不易发现。

右下角新增「观察机位」面板：

- **A / D** 左右转，**W / S** 抬高和压低，**+ / −** 靠近和远离。
- 面板上的六个对应按钮均支持 **Tab** 聚焦和 **Enter** 执行，也可以鼠标点击；焦点的琥珀色描边与选中状态保持区分，按钮具有明确的辅助功能名称及悬停说明。
- 实时显示当前的方位、俯仰和缩放控制读数；这里沿用原查看器的控制量，并不把全身模式的水平缩放半径当成实际三维镜头距离。拖动、滚轮、R 复位、F 切换面部/全身和 H 问候仍保留，面部与身体机位照旧分别恢复。对只关心角色姿态的观众而言，不必用鼠标就能看到从上方观察的构图。

![实际摄影视角及从原生控件坐标复绘的右下角控制面板](portrait-camera-access-preview.jpg)

新增逻辑只在独立的人物小像 UI 实例内，复用原相机移动和缩放功能及原鼠标俯仰范围（-0.05～0.60 rad）。不改历史技术查看器、角色、动作、任何游戏输入映射、原相机参数或场景。状态行由实际输入事件和按钮回调更新，没有新增逐帧刷新。

## 原生验证

- 上、下版以相同独立 Godot 4.7.2 专项运行实际展厅，包含真正的 Viewport 键鼠输入、Tab 顺序、逐按钮回车与快捷键的镜头一致性、焦点描边及字体布局、鼠标和键盘同等俯仰、原范围上下限、R 复位、面部往返、保持身体暂停。旧版 **38 项中 29 项失败**，新版含导出 **38/38**，常规专项 **34/34**，零引擎错误。
- 独立解析实际导出的四个相机／摄影棚 GLB、两份人物 GLB 与布局记录，**25/25**。旧版按 4 次 W 的镜头与默认镜头逐字节相同，新版实际相机高度从 **1.851 米到 3.159 米**，位置只沿原俯仰轨迹变化，默认镜头、原人物蒙皮网格、相机 FOV、三灯与摄影棚几何全部保持原来的数据。
- 原生右下角面板宽 241 像素（1280×720 设计画布），六个按钮实际为 105/106×41 像素，字体、辅助功能名称、焦点、外框与互不相交均已检查。没有实测屏幕阅读器、物理手柄或 Windows。辅助功能名称是可读的引擎控件属性，非完整的无障碍认证。
- 既有十二套相关美术和界面回归 **469/469**，加独立专项 **34/34** 共 503/503，无引擎错误与警告。
- 上图两张人物照片来自实际原生 GLB 机位、灯光、蒙皮与摄影棚资源，以 Blender Cycles CPU 同一 +1.5 EV 审阅曝光渲染；下方面板仅按原生控件位置、大小、文案与字号复绘、示范焦点，并非实时游戏截图。两版动作用的是同一静止姿态。未宣称帧率提升。

## 复现

```sh
godot --headless --path . res://tests/visuals/test_portrait_camera_access.tscn
# 上下版各自使用同一新专项导出到预先创建的目录。
godot --headless --path . res://tests/visuals/test_portrait_camera_access.tscn -- /absolute/after
python tools/art/check_portrait_camera_access_export.py /absolute/before /absolute/after
# 复用上一版原生摄影棚工具，front/rear 文件名在本专项分别表示默认/按 W 抬高，不是背面。
blender -b --python-exit-code 1 --python tools/art/render_portrait_orbit.py -- /absolute/before /absolute/before
blender -b --python-exit-code 1 --python tools/art/render_portrait_orbit.py -- /absolute/after /absolute/after
python tools/art/compose_portrait_camera_access.py /absolute/before /absolute/after docs/qa/portrait-camera-access-preview.jpg
python tests/run_regression.py --godot /path/to/godot --suites portrait_exhibit portrait_orbit portrait_studio_lights portrait_framing portrait_glance portrait_smile neutral_rest neutral_blink greeting_study graphics_keyboard interface_motion compile
```

设计参考：[Godot 官方键盘导航与焦点](https://docs.godotengine.org/en/stable/tutorials/ui/gui_navigation.html)、[Microsoft Xbox 游戏界面导航辅助指南](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/112)。独立专项不改原统一回归表。返回[人物小像](portrait-exhibit.md)。
