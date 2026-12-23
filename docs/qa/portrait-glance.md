# 人物小像：看向一侧，再看回来

**主菜单 → 内容与实验室 → 人物 → 人物小像**。按 **F** 拉近，再按 **G** 或点“看向一侧”。角色先用双眼向一边看，略停，再回到正中；下次按 G 会换边。不是让镜头追着眼睛转，也没有把瞳孔画在屏幕上。选了“减少界面动效”并暂停身体时，它也只在你主动要求时播放一次。

![玩家视角下的左看、正视和右看，以及同一只眼睛的同比例局部；非游戏截图](portrait-glance-preview.jpg)

展厅为原有 **164 骨角色** 加一个仅在这个场景内启用的姿态修饰器。在身体动画计算之后，共用头部坐标轴旋转原来的 `eye.L` 与 `eye.R`。不能给两侧的局部坐标简单施加同一个偏航角：原模型的左右眼关节轴不是平行的。每次侧看包括 0.145 秒移视、0.40 秒停留、0.235 秒回正；手动重复按键不会打断或叠加。这不是自动追踪，正式人物、历史查看器和关卡均不受影响。

## 眼睛动了什么

- 从引擎最终蒙皮时刻实际取样：只有两个眼关节方向改变，约 **16.05°**，全部 164 个关节中心的最大偏差 **0.00012 毫米**。水平瞳孔均值位移约 **3.58 毫米**；眼球、虹膜、瞳孔一起作刚性转动，两侧不走散。
- 眼周皮肤不是完全不动。原蒙皮里有 **98/4,067** 个皮肤顶点带小于 0.11 的眼骨权重，它们自然随动，峰值 **0.472 毫米**。独立检查逐顶点核对这个范围；其余皮肤的顶点位置和切线坐标系、眉毛和嘴唇不变，六个原表面的 UV、索引、材质与六份图像保留。回正的六表面 GLB 与起始文件**逐字节一致**。
- 微笑、眨眼同侧看可以同时使用。切回全身或请求挥手立即取消侧看；若当前焦点在消失的面部按钮，会回到机位按钮。没有修改默认动作、相机位置或原始模型文件。

## 怎样验证

原生专项使用实际按钮 Enter、G、F、H、自动和手动两个引擎更新方式、真实暂停身体，以及历史场景对照。含四次原生面部快照 **28/28**。另以独立程序解读四个 GLB 及原始皮肤权重清单，**70/70**；九套相关工程回归 **376/376**、内容库注册表 **204/204**，无引擎错误。导入沿用一条忽略已有嵌套测试工程的警告。

上图为正式展厅角色在这些状态下的**实际六个面部表面**。取样采用 Godot 4.7.2 修饰器的完成信号；测试遇到未归零的嘴角/眼皮形态权重会拒绝做“仅眼神”的快照。同一稳定机位、同一 Blender Cycles CPU 灯光与 80 样本，不是 Windows 实机截图、实时录像或帧率测量。

```sh
python tests/run_regression.py --godot /path/to/godot --suites \
  portrait_glance portrait_exhibit portrait_smile neutral_blink portrait_framing greeting_study neutral_rest neutral_face_finish compile
# 先建好绝对路径 /absolute/glance
godot --headless --path . res://tests/visuals/test_portrait_glance.tscn -- /absolute/glance
python tools/art/check_portrait_glance_export.py /absolute/glance
blender -b --python-exit-code 1 --python tools/art/render_portrait_glance.py -- /absolute/glance /absolute/renders
```

参考：[Godot SkeletonModifier3D：在动画后修改姿态，在 modification_processed 读取结果](https://docs.godotengine.org/en/stable/classes/class_skeletonmodifier3d.html)、[Godot Skeleton3D：更新模式与 advance](https://docs.godotengine.org/en/stable/classes/class_skeleton3d.html)。
