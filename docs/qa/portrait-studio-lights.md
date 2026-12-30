# 人物小像：在三种灯光下看同一个人

**主菜单 → 内容与实验室 → 人物 → 人物小像**。右上角显示当前灯光，点“切换灯光”或按 **L**，依次切换“原始柔光 → 北窗冷光 → 暖侧光 → 原始柔光”。全身和面部都可以切换；按 **F** 拉近，更容易看到鼻梁和面颊的明暗变化。没有自动轮播，也不必暂停站姿或问候。

![同一实际展厅角色、原生镜头、三种原灯配置的同机位 CPU 对照](portrait-studio-preview.jpg)

- **原始柔光**：第一次进入时与上版一样。每次回到它，会恢复原来三个灯的位置、朝向、颜色、能量和环境光，而不是把近似值写回去。
- **北窗冷光**：主光转向另一侧，环境补光略强；冷光里保留一点暖填充。用于比较同一皮肤、衣料在偏冷光色下的表现。
- **暖侧光**：主光降低并移向侧面；保留另一侧的冷补光。对照图中鼻梁左、右两侧的明暗差更明显。不是把画面整体刷上一层橙色。

三种布光使用原来的 **1 个方向光 + 2 个点光**，只有原方向光投影；没有新阴影通道、屏幕后处理、相机曝光变化或替换角色材质。主光朝向之间实测为 **36.18°**（原始／北窗）、**37.97°**（原始／暖侧）、**73.95°**（北窗／暖侧）。这三个模式只属于该展厅的当前窗口，不写玩家设置，不影响地图灯光或历史技术查看器。

## 输入与图像有什么依据

原生测试从实际展厅载入 164 骨角色，检查默认焦点、Tab 可用的按钮、Enter、L 与按住 L 的重复事件。选择灯光不会移动已暂停的任一关节、改变眼部机位、切换身体片段或中断正在进行的挥手。面部仍可眨眼、微笑、侧看。按钮用文字标出名称和序号，辅助功能名称同时包括当前及下一种模式；它位于右上角，不覆盖左侧动作栏或正中人物。使用“减少界面动效”时，依旧只有主动选择才会切换。

上图是 **Godot 4.7.2 实际导出的一个静止角色、三个光照场景**。每个场景包含同一张 32° 垂直视野的面部镜头、同一片弧形背景及 `KHR_lights_punctual` 中的三盏原灯。以 Blender 的无量纲兼容导入读取它们，用当时引擎的环境光色与能量、相同相机与 72 个 Cycles CPU 样本出图；未加摄影棚软箱或局部调色。Blender 和 Godot 的光照/色彩流程不同，这些不是 Windows 实机截图、实时 FPS 或两套渲染器像素一致性的证明。

原生专项含实际人物和镜头/灯光导出 **40/40**；独立解析 glTF，对照导出色彩、朝向、强度、作用范围、镜头、背景几何和上版默认值 **41/41**。十套相关回归 **293/293**，内容注册表 **204/204**。没有引擎错误；导入保留一条已有的嵌套测试工程提示。

```sh
python tests/run_regression.py --godot /path/to/godot --suites \
  portrait_studio_lights portrait_exhibit portrait_glance portrait_framing portrait_smile \
  neutral_blink greeting_study neutral_rest neutral_face_finish interface_motion
# 先创建 /absolute/studio，接收真实姿势、环境数值和三个 glTF 灯组：
godot --headless --path . res://tests/visuals/test_portrait_studio_lights.tscn -- /absolute/studio
python tools/art/check_portrait_studio_export.py /absolute/studio
blender -b --python-exit-code 1 --python tools/art/render_portrait_studio_lights.py -- /absolute/studio /absolute/photos
python tools/art/compose_portrait_studio_plate.py /absolute/studio/studio.json /absolute/photos /absolute/plate.jpg
```

参考：[Godot 关于三维光源、方向光和点光阴影的说明](https://docs.godotengine.org/en/stable/tutorials/3d/lights_and_shadows.html)、[Khronos 的 glTF 灯光扩展](https://github.com/KhronosGroup/glTF/blob/main/extensions/2.0/Khronos/KHR_lights_punctual/README.md)。返回[人物小像入口和操作](portrait-exhibit.md)。
