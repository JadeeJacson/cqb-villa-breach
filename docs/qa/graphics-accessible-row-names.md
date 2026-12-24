# 画质设置：焦点控件包含设置名，而不只是值

旧版把左侧设置名和右侧可以聚焦的按钮分开摆放。视觉上可以看出「渲染分辨率」对应「70%」，但按钮本身只有「70%」。多个按钮都叫「开」「关」或「标准」，没有足够的辅助功能上下文。

现在每个动态设置控件都把同一行的设置名写入 Godot 的原生辅助功能名称，并把原本供鼠标悬停/键盘焦点查看的说明写入辅助功能描述。勾选、下拉、减弱界面动效、稳定装饰灯都走同样的规则。界面排版、焦点顺序、显示的选项值、画质预设与保存行为均未改变。

Godot 4.7.2 的 [Button 实现](https://github.com/godotengine/godot/blob/4.7.2-stable/scene/gui/button.cpp#L147-L157) 会把当前按钮文字追加到显式名称。故这里只设置稳定的设置名，不再手动拼接当前值；切换时既不用缓存旧值，也避免同一个值被引擎拼两次。提示文字使用 [Control.accessibility_description](https://docs.godotengine.org/en/stable/classes/class_control.html#class-control-property-accessibility-description)。

## 验证范围

- 官方 Godot 4.7.2，真实面板、键盘焦点、字体、主题、动效帮助类及显示/渲染两组实际设置表项。使用独立内存后端，不写用户存档。
- 11 行控件（9 个画质设置和 2 个舒适度选项），逐项聚焦检查名称、描述和原可见提示。实际送入键盘事件检查下拉框打开、选择及关闭，复选框切换，就地更新开关，重建行后焦点与新状态，以及关面板后焦点归还。父版 54 项有 26 项失败；修复后 **54/54**，无引擎错误。
- 验证的是 Godot 原生控件属性和键盘交互，不是读屏软件的实际播报。沙箱无法打开私有测试 D-Bus，未把 Linux AT-SPI、Windows Narrator/NVDA 或完整游戏启动列入通过项。

如在完整工程复查，请在**独立、可丢弃的用户数据目录**中运行，避免测试切换选项写到日常偏好。Linux 示例：

```sh
qa_data=$(mktemp -d)
XDG_DATA_HOME="$qa_data" godot --headless --audio-driver Dummy --path . \
  res://tests/ui/test_graphics_accessible_rows.tscn -- --isolated-settings-qa
```
