# 画质面板：分页快捷键

打开画质面板后，Ctrl+PgDn 切到后一页，Ctrl+PgUp 切到前一页；首尾相连。焦点落在刚打开的分组，普通 Tab 接着操作。翻页不更改画质预设或任何设置。每个选中的分组有常驻下划线，并设置 Godot 原生按钮的按下状态，因此不必只凭文字颜色判断。键盘焦点框与选中标记是独立的。

测试直接实例化生产面板，以内存设置后端和六个实际分页标识、名称，在引擎的原生视口中派发键盘输入。检查双向换页与绕回、选择焦点、不接管无修饰键或其他组合、原生弹窗内翻页不切走、还焦；显示标记不遮挡命中，也不会进入 Tab 链。父版 8/201，修改后 201/201，既有辅助名称与控件行为检查 54/54。此为 Godot 4.7.2 局部界面验证，不是外部读屏软件或 Windows 实机测试。

参考：[Godot BaseButton](https://docs.godotengine.org/en/stable/classes/class_basebutton.html)；[InputEvent 传播顺序](https://docs.godotengine.org/en/stable/tutorials/inputs/inputevent.html)。
