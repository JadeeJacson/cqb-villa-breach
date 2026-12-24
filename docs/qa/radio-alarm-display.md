# 闹钟收音机：不再显示假数字

以前道具库描述说 LED 时间在走，实际只有三组盒子拼成的随机符号和两个冒号点，位置与标准七段数码管不对应，整串又始终不变。现在用正确的七段布局绘制完整四位 24 小时时间，细段两端有小倒角。冒号两点稳定亮着，不进行闪烁。

![同一默认种子的闹钟收音机：左旧、右新；上方相同全机位，下方相同正面近景。实际工厂 GLB 固定光照 CPU 渲染，并非游戏截图。](radio-display-preview.jpg)

- 继续用原红色自发光材质与原深红屏幕。四位数、冒号和层间留缝都落在原 9.5×4.2 厘米牌面之内；不变更机壳、喇叭格栅、旋钮、天线、电源指示灯，也不为数码管增设照射房间的灯。
- 使用原装饰挂钟相同的默认 10:09 起点和进程单调时间，入树及再次入树立即采样，按真实经过的整分钟改变读数，过午夜正常归零。视觉时钟仍是房间摆件，不是任务计时器，不修改游戏计时或流程。
- 实际显示为一份原生正面网格，而不是一段灯建一只盒。默认 10:09 共 84 个显示三角面，整件共 560 面（旧工厂默认 704 面，原预算 790）。同一分钟内不重建网格；仅当分钟变化时重组可见段，未据此声称提高了关卡帧率。

## 验证

用官方 Godot 4.7.2、核对过父提交 Git 指纹的独立道具工厂夹具。旧版五项可运行的基础检查中，两项因没有标准四位显示及控制器而失败，新版展开专项 **61/61**（含实际导出）。通过真实网格的逐段三角面求交独立读出 0–9 的笔画、四位时分、冒号、分钟与午夜边界，以及正面绕序和原牌面范围；还在原生挂钟与收音机上共同采样四个时刻，验证相同装饰时间，检查不同种子、离树重入和暂停状态。八套相关原有专项 **394/394**，本次通过的运行无引擎错误；没有做整场景、Windows 或实时 GPU 验收。

```sh
# 在父版和本版运行同一原生测试分别导出 parent.glb 和 current.glb。
godot --headless --audio-driver Dummy --path . --script res://tests/props/test_radio_display.gd -- /tmp/current.glb
blender -b -noaudio --python-exit-code 1 --python tools/art/render_radio_display.py -- /tmp /tmp/radio-comparison
```

参考 [Godot Time 的单调时间](https://docs.godotengine.org/en/stable/classes/class_time.html)、[SurfaceTool 网格构建](https://docs.godotengine.org/en/stable/classes/class_surfacetool.html)。
