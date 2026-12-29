# 中立角色肖像：让眼皮眨一次

运行 `scenes/labs/character_v2_lab.tscn`，按 **F** 对准脸，再按 **V** 或点 **Blink once [V]**。眼皮用 0.09 秒闭合、停留 0.035 秒、用 0.145 秒张开。暂停身体动作也能看；中途回到全身机位会直接恢复睁眼。默认不自动眨，长按也不连播。

| 睁眼（权重 0） | 闭眼（权重 1） |
| --- | --- |
| ![相同机位下睁开的双眼](neutral-blink-open.jpg) | ![同一头部的眼皮闭合](neutral-blink-closed.jpg) |

图中是实际交付的头部、眼球、眉毛、材质与变形数据，在固定灯光下用 Blender Cycles CPU 渲染的局部特写，不是游戏实时截图。另检查了权重 0.5 和从侧面偏转 28° 的开闭状态。眼球没有隐藏，虹膜和皮肤没有切换贴图；运动来自眼周网格本身。

## 数据与边界

- 中立头部增加一个 glTF 原生形态 `NeutralBlink`，默认权重为零。新增缓冲区 20,356 字节：只记录 644 个眼周顶点的位置变化、810 个法线变化，左右数目相等；最大位移小于 8 毫米。嘴唇的对应目标是零。
- 重新打包仅对内容指纹匹配的中立头启用，不把表情移植到其他角色。只移除已知附加资源后，原头部文件的 SHA-256 必须仍为 `0e6350084481e3d76bb7370a213a8d05ef9f3435d0e400b3882b3e79fc88e477`，骨架、材质和九段原动画不容许任何其他更改。
- 按钮只在独立美术查看器的脸部机位出现。运行时只写这一实例的形态权重，不写骨骼、不动另一个角色，也没接到游戏内人物或武器系统。

## 复验

```sh
python3 tests/run_regression.py --godot /path/to/godot --suites neutral_blink portrait_framing neutral_skin neutral_brow neutral_face_finish
python3 -m unittest discover -s tests/tools -p 'test_neutral*asset.py' -v
```

本次用了 Git 指纹校验的生产角色、贴图、字体、主题、实验场与相关脚本，在云端用官方 Godot 4.7.2 验证：眨眼控制 28/28，连同原肖像构图和三组面部材质检查共 **108/108**，最终测试无引擎错误或警告；另有 **14/14** 个独立打包、几何及纹理测试通过。包括零默认权重、暂停时逐骨骼不变、重复按键、镜头取消、长帧和第二个角色不受影响。定向工程使用原项目的 1280×720 画布拉伸和原主题；不是整图游玩或 Windows GPU 帧率验收。

资料：[Godot 4.7：按实例设置形态权重](https://docs.godotengine.org/en/4.7/classes/class_meshinstance3d.html#class-meshinstance3d-method-set-blend-shape-value)、[glTF 2.0：形态目标](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html#morph-targets)。
