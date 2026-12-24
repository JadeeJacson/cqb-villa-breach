# 人物小像：从主菜单看角色表演

打开 **主菜单 → 内容与实验室 → 人物 → 人物小像**。也可以在内容库搜索“人物小像”。这是单独的中文展厅，不必进入历史技术查看器、开一局游戏或准备存档。先看自然站姿，按 **H** 向角色打个招呼，再按 **F** 拉近镜头，观察 **V** 眨眼、**M** 微笑、**G** [看向一侧](portrait-glance.md)。在全身或面部机位按 **L**，可[换三种摄影棚布光](portrait-studio-lights.md)。关闭展厅会回到仍打开的内容库。

![人物小像全身展示及左侧中文按钮；按原生位置和真实角色动作重建的导览图，非游戏截图](portrait-exhibit-preview.jpg)

## 不用鼠标也能看

- 主菜单从无焦点开始按三次 **Tab**，依次经过画面设置、静音和内容库，**Enter** 打开。进入内容库后，Tab 可走到分类、搜索框、启动按钮和返回；列表会跟随焦点滚动。
- **J** [轻轻点头](portrait-nod.md)，不改变原身体播放状态；**N** 自然站姿；**H** 切回全身、挥手一次、自动放下。**F** 切换全身和面部；只有在肖像机位才出现眨眼、微笑和侧看；再次侧看会换边。**P** 暂停或继续身体动作，独立表情仍可观察。
- **A / D** 旋转，**W / S** 调整俯仰，**− / +** 缩放，**R** 复位当前机位。也可使用右下角[六个可聚焦的观察按钮](portrait-camera-access.md)；拖动和滚轮仍可用。**Esc** 或“关闭展厅”只退出独立窗口。
- 已启用“减少界面动效”时，首次打开是真正停止的中立姿势，不会自动呼吸。主动按 H 仍可看一次问候，结束后回到静止。没有增加关卡触发器、修改已保存的生涯或改动历史查看器默认的九段动画。

## 证据与边界

导览图的人物来自 Godot 4.7.2 展厅实际加载的九个可见蒙皮部件，使用正在播放的问候动作；等过真实切换混合后再定位到 1.16 秒，并在原骨架上确认右腕已高于同侧肩至少 7.5 厘米。用实际展厅 1280 × 720 透视相机的位置、朝向及 40° 垂直视野，在 Blender Cycles CPU 固定灯光下渲染。左侧文字、尺寸、字号与位置来自真实运行时控件；着色和焦点外观为示意复刻。没有把 CPU 图称为游戏截图，也没有验证显卡帧率。

- 用真实主菜单的焦点及 Enter 信号检查路由；实际内容库里的分类、搜索结果、按钮回调和进程启动器都参与测试。仅给子进程增加无界面与限定帧数参数，它正常退出，父进程继续运行。
- 同一个展厅场景另行验证：只有中立人物、初始焦点、面部控件显示与隐藏、动作切换、姿势与实际表情权重、相机复位、暂停状态、两种退出入口和减少界面动效。导出专项 36/36，内容库注册表独立检查 204/204，完整工程九套相关回归 383/383，无引擎错误。另保留了一条已有的嵌套测试工程导入警告。
- 相关回归验证的是原生场景、UI 输入与状态，不是人工在 Windows 上实机观感或演出录像。本次新增是能直接进入的展厅；模型与[原有问候](friendly-greeting.md)、[原有微笑](portrait-smile.md)本身不是重新制作的。

## 复查

```sh
python tests/run_regression.py --godot /path/to/godot --suites \
  portrait_exhibit portrait_smile neutral_blink portrait_framing greeting_study neutral_rest graphics_keyboard master_mute compile
# 先建好绝对路径 /absolute/proof，原生导出九个可见部件与控件/机位数据
godot --headless --path . res://tests/visuals/test_portrait_exhibit.tscn -- /absolute/proof
blender -b --python-exit-code 1 --python tools/art/render_portrait_exhibit.py -- /absolute/proof /absolute/proof/figure.jpg
python tools/art/compose_portrait_exhibit.py /absolute/proof /absolute/portrait-exhibit-preview.jpg
```

参考：[Godot 官方：键盘与手柄的 UI 导航、焦点以及初始 grab_focus](https://docs.godotengine.org/en/stable/tutorials/ui/gui_navigation.html)。

后续修订：[360° 环绕时背景不会遮住角色](portrait-orbit.md)。
