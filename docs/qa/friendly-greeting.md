# 角色动作：抬手，挥一挥，再回到自然站姿

**当前入口：** [主菜单 → 内容与实验室 → 人物 → 人物小像](portrait-exhibit.md)。展厅使用中文按钮；下面保留历史技术查看器的操作及验证证据。

在 **Character V2** 美术查看器里按 **H**，或点右侧的 **Say hello [H]**。角色抬起右手，在脸旁摊开手掌、往返挥动，再放下手臂，自动接回原来的中立呼吸。不需要一直按键；空格暂停或继续，N 可以中断动作。

![角色从放松站姿到右手抬起，两张特写使用相同镜头](friendly-greeting-preview.jpg)

左图是实际人物在 0 秒的全身姿态。右两图是同一段动作在 1.16 秒、1.53 秒的蒙皮结果，镜头完全相同。素材取自 Godot 4.7.2 实际查看器的 9 个可见模块，在 Blender Cycles CPU 固定光照下渲染，每像素 48 样本。这不是游戏实机录像或帧率测试。

## 设计与验证

- 3.20 秒的一次性动作 `neutral/hello_once`。使用原 164 骨人物中的右臂、右腕和手指 20 个旋转关节。根据腕部与实际指根位置建立掌面方向，避免把模型的腕轴误当作手指方向。仅查看器主动启用，不改变其他实例的默认动作；原先的 9 段烘焙动画和模型资源未改。
- 在 1.30 秒的采样中，右腕比同侧肩高 **14.6 厘米**。两端挥动采样间中指末节在水平方向移动 **13.6 厘米**。手起落全程按 30 Hz 抽取 96 个连续间隔，中指末节最大单步为 **9.0 厘米**，检查的关节最大单步转角为 **11.9°**。左右姿态、手掌朝向、手指张开、起止对齐和双脚／骨盆／另一只手的稳定均在原骨架上检查。
- 独立读取导出的 3 个 GLB，与上一阶段自然站姿的原生导出对照：17 个渲染表面、17 种材质、21 张图像，网格索引、UV、材质与贴图未换。两只手套共 3,631 个顶点，其中 1,816 个保持静止、1,815 个随右手抬高；两个挥动端点之间，可见手套顶点最大位移 **15.1 厘米**。脸、裤装未漂移；颈根与肩部共享权重的少量接缝顶点允许自然拉动，不把领口误算作脸部变形。
- 改动前，专项在前 4 项里检出 2 项失败：入口及动作均不存在。最终专项覆盖真实按钮焦点及回车、H/N/空格、实际播放完毕信号与自动返回、人物骨骼和实例隔离。专项 **25/25**，含独立取样导出时 **28/28**；完整工程 9 套相关回归 **332/332**，无引擎错误。图像的实际取样文件与最后一次核查的 GLB 逐字节一致。不接入第一人称或正式玩法。

## 复查

```sh
python tests/run_regression.py --godot /path/to/godot --suites \
  greeting_study neutral_rest neutral_blink portrait_framing neutral_skin neutral_brow neutral_face_finish character_fabric compile
# 建好两个绝对输出目录，各自导出真实人物快照
godot --headless --path . res://tests/visuals/test_neutral_rest.tscn -- /absolute/rest
godot --headless --path . res://tests/visuals/test_greeting_study.tscn -- /absolute/hello
python tools/art/check_greeting_export.py /absolute/rest/neutral-rest.glb /absolute/hello
blender -b --python tools/art/render_neutral_rest.py -- /absolute/hello /absolute/frames hello
```

参考：[Godot Animation：三维变换轨道与插值](https://docs.godotengine.org/en/stable/classes/class_animation.html)、[Godot Skeleton3D：骨架坐标与静止姿态](https://docs.godotengine.org/en/stable/classes/class_skeleton3d.html)。
