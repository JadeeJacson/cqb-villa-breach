# 人物 V2 美术研究：新增自然垂手站姿和呼吸循环

打开原人物 V2 独立研究场（实验室的历史人物入口，或直接打开 `res://scenes/labs/character_v2_lab.tscn`），按 **N** 或点右上角 **Neutral rest [N]**，进入中立自然站姿。双手自然垂放于身体两侧，不持道具，观看一轮舒缓的 4.2 秒呼吸。空格暂停，F 切到脸部观察，V 仍可以手动眨眼。

![实际绑定模型的中立站姿与吸气端点的正面、侧面](neutral-rest-preview.jpg)

图为原有骨架和可见人物部件在 `neutral/rest_breath` 的 0.0 秒和 2.1 秒取样后的真实蒙皮网格，在相同摄影棚、机位、灯光和种子下用 Blender Cycles CPU 64 样本渲染。呼吸幅度故意很小，图片适合检查站姿、手臂和脚的位置，实际循环动作请在实验场播放。这不是实时 Windows 截图、第一人称功能或正式玩法动画验收。

## 动作与范围

- 原有 9 段烘焙动作、角色 manifest、glTF、骨架及原始材质均未修改。新动作是独立的 AnimationPlayer 库 `neutral/rest_breath`，只给实际原版 V2 美术查看器配备，不自动切换现有默认动作，不写其他角色实例或游戏人物。
- 由 164 骨实际局部静止变换确定基础姿势，将双臂轻轻放低，保留原有骨长和轴向扭转；实际腕点位于髋侧约 ±0.304 米，高约 0.910 米。呼吸使用平滑余弦节奏，上背和颈部轻动，肩带小幅上抬，真实取样头部吸气上抬 **5.15 毫米**、手腕上抬 **5.74 毫米**；两只脚、骨盆和全部腿/趾骨固定。首尾 164 骨全部回到同一状态。
- 位置、旋转、尺度仍由 AnimationPlayer 单独驱动。既有手动眨眼形态不写骨骼，暂停身体时眨眼不会推进中立动作；其他角色独立拥有动作资源。新的键盘及可聚焦按钮在右上，避免原底部九个按钮已经占满画布的情况。

## 验收

原版缺少该功能：同一专项先执行的 5 项有 2 项失败（新入口及新库不存在，其余此阶段依赖的检查没有执行）。在新版本初次 UI 验收中发现追加到底部的新入口超出 1280×720 画布，已移至右上脸部控制下方，并按 AnimationPlayer 的实际播放时间等候收敛；最终 **31/31**，包含有真实焦点的按钮、N 键、实际过渡与循环、骨骼姿态和第二实例隔离。

无窗口 dummy renderer 第一次不能直接调用 MeshInstance3D 渲染器蒙皮快照接口，故使用独立 CPU 审查导出器：从真实 Godot 读取可见 9 个模块的顶点、皮肤权重、骨姿态及逆绑定，逐顶点先验算静止空间的公共坐标修正（最大误差约 0.00086 毫米），再计算两帧的蒙皮顶点及法线。该导出工具只存在于测试中，不接入游戏运行。最终 UI 修正后重新取样导出的两个 GLB 与已经渲染的姿态文件 SHA256 逐字节一致。完整运动的键盘与时间断言直接在 Godot 中执行，不由图片替代。

完整生产工程官方 Godot 4.7.2 八套相关回归 **307/307**（含 153 编译探针），0 引擎错误；导入仅提示嵌套测试工程。原中立头部和贴图打包回归也 **14/14** 通过。

```sh
python3 tests/run_regression.py --godot /path/to/godot --suites \
  neutral_rest neutral_blink portrait_framing neutral_skin neutral_brow neutral_face_finish character_fabric compile
python3 -m unittest discover -s tests/tools -p 'test_neutral*asset.py' -v
# 先建立 GLB 输出路径
godot --headless --path . res://tests/visuals/test_neutral_rest.tscn -- /absolute/path/glbs
blender -b --python tools/art/render_neutral_rest.py -- /absolute/path/glbs /absolute/path/review
```

参考：[Godot Animation（位置、旋转及尺度轨道）](https://docs.godotengine.org/en/4.7/classes/class_animation.html)、[Godot Skeleton3D](https://docs.godotengine.org/en/4.7/classes/class_skeleton3d.html)、[Godot MeshInstance3D](https://docs.godotengine.org/en/4.7/classes/class_meshinstance3d.html)。

后续表演修订：[双手手指的自然放松曲线](neutral-digits.md)。原先的身体呼吸轨与历史验证保留。
