# P23 · 完整正式别墅实际原生绘制与失败封闭

2026-10-24；生产场景基于9ed924c（P22），不是main合并态；本次只改截图驱动和编译覆盖，不改正式地图渲染配置或性能门槛。

## 实际结果
- 原生X11 / Compatibility / llvmpipe（纯CPU）+Xvfb+Dummy音频。正式整栋别墅/30门/37房间仍用生产场景；初始化level_ready约3秒。最终3张960×540 PNG均save=0，exit0，0引擎错误，1条V-Sync不支持警告。
- **并非实时运行/目标显卡验收**。等待真实draw的实测menu 36.7秒、初始玩家视角110.8秒、paused109.1秒，软件环境非常慢。不是把这些数值当纯GPU帧时间；也不能称60FPS或低配优化通过。
- 最初240秒外部时限只保存menu，exit124，不是成功。最终截图驱动改为等待真实frame_post_draw，避免多次强制重绘，外部取证预算660秒；**游戏回归、路径和发行性能阈值均未放宽**，初始化默认45秒不变。
- 旧截图驱动不会检查PNG保存错误，还把菜单叫briefing、首次玩家视角叫running。现明确拒绝headless、无输出、非法readiness override、目录/图像/保存失败，并使用menu/opening/paused语义。无头负例正确exit1；首个未修复驱动parse失败+timeout原始记录保留。
- 实际最终运行使用`capture-used.gd`（其中名字仍为briefing）：**这一张实际只有门/灯光/HUD，立刻暂停冻结了打字机和拔枪，不能据此认证开场简报可读或武器可见**。目视发现后当前驱动已改名opening并修正注释；没有涂改原始日志或图片。主菜单和真正暂停菜单也已目视检查。
- `images.json`记录3张原件哈希；只将`formal-paused.png`无损base64入库，`python decode.py`校验恢复。其余原件在任务工作区保留，不声称3张全入库。
- P23驱动纳入编译探针：85/0；UI22/0，0引擎错误/警告。之后只调整标签/注释；后续训练阶段再次总编译覆盖。

## 复现
`ROUND2_CAPTURE_DIR=/absolute/output GODOT_SILENCE_ROOT_WARNING=1 LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a -s '-screen 0 960x640x24' /path/to/official-godot-4.7.2 --path /path/to/project --display-driver x11 --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy --resolution 960x540 res://tests/villa_round2/capture_formal.tscn`

这是实际正式场景绘图连通性/静态暂停UI证据，**不是连续玩家路线录像、可见首人称武器验收、Windows发行包、4060性能或人工盲测**。仍不能标A–H全完或合并main。
