# 画面舒适选项：稳定室内装饰灯

在主菜单或暂停菜单打开 **画质与性能 → 显示与分辨率 → 室内装饰灯闪烁（辅助选项）**，把「标准」改为「稳定」。键盘可从「减少界面动效」按 **Tab** 到这一行，再按 **Enter** 切换。默认仍是「标准」。选择会随玩家设置保存，切换画质预设、恢复默认画质或改变界面动效不会改写它。

「稳定」只控制使用 `LampFx` 的灯具。原先会跳变的荧光灯启动、老旧灯具的周期性忽明忽暗、白炽灯的微闪与短时降亮改成稳定输出。已亮的灯从当前灯光及灯芯各自实际输出平顺恢复，不重复表演冷启动。断电仍会熄灭，重新通电用 0.45 秒从暗到亮；灯光预算仍可把光源隐藏。切回「标准」即可恢复原本的灯具表现。本选项不会关闭其他画面特效，**不是全游戏去闪烁模式或光敏安全认证**。

![相同输入状态下，标准模式与稳定模式两种装饰灯的静态能量曲线](steady-fixture-traces.png)

上图是实际 Godot `Light3D` 光源能量除以额定能量的采样，不是屏幕亮度或物理光度测量。两条荧光灯曲线都从冷机通电开始（120 次/秒、取 0.6 秒）；老旧灯从同一确定性周期的暗区开始（30 次/秒、取 7 秒）。静态图可以对比变化，不必播放闪烁视频。

## 验证

- 原版在真实主菜单缺少入口和独立设置，同一基线运行的三个先决检查有两个失败。新专项 **43/43**，同时导出数据时为 **44/44**，包括真实 Tab/Enter、暂停时设置、焦点留在控件、设置保存与重新读取。
- 开启后逐个验证原控制器的四种模式：每盏冷机在 100 个样点中只增不减，后续 480 个样点（8 秒）维持额定值；发光材质与光源同步，预算隐藏、关电、独立的第二盏灯仍正常。另测工作中的故障灯恰处全暗时再切设置，不会在下一帧直接跳到满亮。
- 完整工程九套相关回归 **461/461**，无引擎错误；导入仅提示跳过嵌套测试工程。
- 此项是 Linux 无窗口 Godot 4.7.2 对界面输入、灯具资源与输出值的实测，未测 Windows 显示器输出、不同刷新率或临床效果。

```sh
python tests/run_regression.py --godot /path/to/godot --suites \
  steady_fixtures lamp_startup interface_motion graphics_keyboard graphics_settings ui backdrop_rest menu_background compile
godot --headless --fixed-fps 60 --path . res://tests/ui/test_steady_fixtures.tscn -- /absolute/path/traces.json
python tools/art/plot_fixture_comfort.py /absolute/path/traces.json /absolute/path/graph.png
```

设计参考：[Microsoft Xbox Accessibility Guideline 117：视觉干扰与动效设置](https://learn.microsoft.com/en-us/xbox/accessibility/xbox-accessibility-guidelines/117)、[118：光敏影响](https://learn.microsoft.com/en-us/xbox/accessibility/xbox-accessibility-guidelines/118)、[Godot：键盘导航与焦点](https://docs.godotengine.org/en/stable/tutorials/ui/gui_navigation.html)。参考这些指南设计了独立开关与焦点顺序；它们不代替对整部游戏输出的检查。
