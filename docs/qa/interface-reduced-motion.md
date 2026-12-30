# 界面舒适模式：减少不必要的动效

位置：主菜单或暂停菜单 → **画质与性能 → 显示与分辨率 → 减少界面动效（辅助选项）**。默认「标准」，回车或点击改为「减少」。即时保存。不属于画质预设，所以切换或恢复画质不会把它关掉。

| 部位 | 标准 | 减少 |
| --- | --- | --- |
| 主菜单 3D 背景 | 保留原慢推镜头/淡黑 | 当前镜头与 4 幅背景窗帘立即定格，解除淡黑；不重置机位或布料折痕 |
| 主菜单页与页底提示 | 逐块淡入、定时提示过渡 | 内容立即显示，提示计时器停止 |
| 暂停与画质面板 | 原 0.16s / 0.14s 淡入 | 立即显示 |
| 鼠标悬停 | 原 0.12s 高亮渐变 | 即时高亮，仍有原反馈 |
| 加载门 | 内容淡入、装饰旋转、进度段来回扫 | 不透明底色与实时状态文字，静止装饰，隐藏来回扫的不定进度条 |
| 结算 | 评级与条目装饰性动画 | 评级与所有条目立即显示 |

「减少」只控制非必要的界面装饰；不改游戏内镜头、角色、碰撞、画质或任何玩法。原「菜单背景」选项在减少模式期间暂时停用并说明原因，但其偏好不会被覆盖；恢复「标准」时按原偏好决定镜头动/静。加载门保留短加载最短展示时间、长加载 hold/step/finish、换景错误和防卡死兜底，不提前露出尚未准备好的画面。用户在某个短过渡进行到一半时开启减少动效，也能立即抵达原最终显示状态，而不会留下文字半透明或加载层卡住。

## 验证

```sh
python3 tests/run_regression.py --godot /path/to/godot --suites interface_motion loading_gate graphics_keyboard graphics_settings ui menu_background walk_camera
```

专项测试使用真实的主菜单、暂停菜单、画质面板、结算显示控件及全局加载门，向实际 Viewport 发送键盘事件；首批 29 项在原版有 23 项失败，修复后全部通过并增补到 36 项。同时扩展加载门验证至 26 项，覆盖真正的 SceneTree 换景、最短展示、长加载 hold、状态文字、进行中切换偏好和收门过程。布局审计和常规画质键盘遍历继续使用原来的测试。此工作不会宣称实现完整无障碍认证，也不假定做过真实显示设备的观感测试。

参考：[Godot Tween](https://docs.godotengine.org/en/stable/classes/class_tween.html)、[W3C 减少互动动画](https://www.w3.org/WAI/WCAG22/Understanding/animation-from-interactions.html) 和 [暂停/停止/隐藏不停的内容](https://www.w3.org/WAI/WCAG22/Understanding/pause-stop-hide.html)；后两项用于设计参考，而非网页标准合规声明。

最终九套工程回归 452/452，通过，0 引擎错误。另对早先的 ObjectDB 退场提示做独立复核：命令行 `--quit-after` 直接截断时曾出现提示；使用保存的减少动效偏好启动，再通过真实主菜单「退出」走既有音频 drain/退出路径，三次均返回 0，启动时均有两项音频播放引用，最终详细日志均无错误、警告或泄漏。没有把强制截断提示武断归因于新界面，也未改动音频系统。

## 背景窗帘与空转回归

原来的「减少」只让镜头停住，菜单场景的四幅窗帘仍像普通房间一样摆动。现在镜头和菜单布料共同响应实际生效的菜单动效偏好；静止时五个节点不再接收每帧回调，恢复时沿各自原来的时刻继续，不积攒追帧。两项用户偏好仍独立保存。真正关卡的窗帘不订阅界面开关，仍正常随风摆动。这个优化只统计回调，不宣称节省了多少 FPS，也不等于停止渲染整个界面。

在 Godot 4.7.2 的正式启动场景，用固定 60 Hz 的引擎帧读取四块真实导入窗帘的变形权重、时钟及相机姿态，并比较一块通过普通房间装配方式启用的真实布料。覆盖首次进入、两项偏好的组合、暂停/恢复；旧实现 18 项有 7 项失败，修复后 18 项全部通过。注意 Godot 在节点入树时会为实现了 `_process` 的脚本自动启用处理；菜单布料必须在 `_ready` 执行初始偏好，否则首次进入仍会空转。

```sh
python3 tests/run_regression.py --godot /path/to/godot --suites backdrop_rest curtain_breeze interface_motion menu_background
```

参考：[Godot Node.set_process](https://docs.godotengine.org/en/stable/classes/class_node.html#class-node-method-set-process)、[Godot 信号](https://docs.godotengine.org/en/stable/getting_started/step_by_step/signals.html)。
