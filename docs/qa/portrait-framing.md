# 中立角色动作预览：按 F 对准脸，再按一次回到原机位

**入口：** 在 Godot 中运行 `scenes/labs/character_v2_lab.tscn`。点右上角 **Frame face [F]** 或按 **F** 切到脸部；拖动可环绕，滚轮调节距离。再按 F 或点 **Full figure [F]**，恢复之前的全身视角，包括自选的角度、距离和镜头视野。已暂停的动作不会突然继续播放。

在脸部机位，还可以点 **Blink once [V]**，单独检查眼皮闭合再打开；操作与对照图见[中立角色眨眼](neutral-blink.md)。

![相同中立姿态，左为之前的全身机位，右为新的脸部机位。](portrait-framing-preview.jpg)

以前滚轮最近也只能到 2 米，而且绕着躯干转。现在将镜头目标放在**当前姿态**的两眼骨骼中点下方 3.5 cm，给眉眼、鼻子和下颌都留出空间；肖像模式可在 0.40–0.95 米之间环绕。只读骨骼坐标，不改动画、蒙皮或人物位置。这是独立美术预览场景的工具，不是游戏内玩家相机，未改变关卡或动作片段。

## 用实际角色和摄像机验证

在 1280×720 视口，以同一无武装姿态 `finger_articulation` 的 0.3 秒为例，官方 Godot 4.7.2 对真实骨骼做屏幕投影：

| 机位 | 屏幕上两眼骨骼中心的距离 |
|---|---:|
| 默认全身 | 14.78 px |
| F 键肖像 | 127.54 px（约 8.6 倍） |

验证包括骨骼位置跟随、镜头到目标的轨道半径、滚轮两端、按钮和按键、忽略按键连发、回到自定义全身机位、保持动画和暂停状态。专项修复前只完成到 4 项，其中缺少按钮与切换功能两项失败；修复后完成 30/30 项。

比较图不是游戏实时截图：用 Godot 读出同一姿态的实际蒙皮顶点、材质和两个镜头变换，再在固定摄影棚灯光下做 Blender Cycles CPU 渲染。按 1280×720 换算，Blender 两个机位的眼距同样为 14.782 与 127.539 px。用真实游戏窗口查看请打开上述实验场景。

```sh
godot --path . res://scenes/labs/character_v2_lab.tscn
python3 tests/run_regression.py --godot /path/to/godot --suites portrait_framing neutral_face_finish neutral_brow neutral_skin
```

需要从**有图形显示**的 Godot 实例保存原生效果时，可使用该场景已有的截图入口并设置 `CQB_CAPTURE_VIEW=portrait`、`CQB_CAPTURE_CLIP=finger_articulation`、`CQB_CAPTURE_TIME=0.3`、`CQB_CAPTURE_PATH=/absolute/path/portrait.png`。不要把 headless 的数值测试当作实时画面或帧率验证。

依据：[Skeleton3D：骨骼姿态相对骨架的坐标](https://docs.godotengine.org/en/stable/classes/class_skeleton3d.html#class-skeleton3d-method-get-bone-global-pose)、[Camera3D：将三维点投影到屏幕](https://docs.godotengine.org/en/stable/classes/class_camera3d.html#class-camera3d-method-unproject-position)。

最终阶段回归：官方 Godot 4.7.2 重新导入成功，15 个相关套件共 521/521 项通过，所有进程退出码为 0，无引擎错误或超时。两条警告为预期的嵌套测试工程与空镜头备用路径。
