# 人物自然站姿：双手不再保持张开的作者姿势

在人物小像里，旧版虽然已把手臂垂放并制作缓慢呼吸，但手指仍基本沿用导入模型的张开姿势。近看静止的两只手，四指只略微弯曲，表现比较僵硬。现在每只手的食指至小指自然向掌心弯曲，外侧几指的幅度逐渐加大；没有握拳，也没有改变原来的问候动作。

![实际中立姿态的两种机位和问候动作，同一原生蒙皮网格前后对照](neutral-digits-preview.jpg)

## 表演设计与边界

- 从已有骨架的腕点、指根取得掌心坐标轴，左右镜像处理；在各自的静止关节坐标中给两手共 24 根手指关节添加温和的旋转，不去改原始骨骼尺寸、蒙皮权重、指根位置、拇指、手腕、自然站姿的身体、呼吸周期或其他原始烘焙动作。
- 食指到小指的两节指骨夹角（实际 Godot 骨架测量，近似左右相同）为：

| 手指 | 原有站姿 | 放松站姿 |
| --- | ---: | ---: |
| 食指 | 12.26° | 23.12° |
| 中指 | 7.28° | 21.70° |
| 无名指 | 8.69° | 24.87° |
| 小指 | 10.21° | 28.98° |

这些是中立美术表演的选择，不是医学测量或真人动捕。手指位置调整只发生在独立的自然站姿研究动画，问候沿用这个姿势作为起止；普通角色默认动作和其他九段原始动画不改变。不新增几何、材质、贴图、动作触发、物理功能或其他用途。

## 实际验证

- Godot 原生专项含实际两份姿态导出 **52 项**，上版 10 项未达新放松姿势的目标；新版 **52/52**，常规运行 **49/49**。呼吸循环仍准确闭合，两手逐指的长度不变；问候 1.3 秒的摊开手掌保持原有姿势，问候起止恰好与新版站姿相合。
- 独立解析父版及新版四个 GLB、两份骨架快照 **39/39**。静止 24 根手指关节的变换变化，其他 140 根骨骼不变；问候举手期间只有另一只放松手上的 12 根手指变换改变。所有 17 个渲染表面的索引、UV、原材质、纹理和节点变换一致。手套最大实际表面移动 **3.362 cm**，与手指绑定的小装饰表面跟随约 **2.255 mm**；举起的摊开手掌网格两版差异仅为导出量化误差（最大约 **0.049 mm**），其骨骼一致。非手部模型没有被替换或调整。
- 单独读入四个实际原生 GLB，在 Blender 的可见三角网格对上检查是否新增重叠，排除本来紧贴手套的装饰表面。两个取样姿势原有的 1 与 4 对三角重叠保持不变，没有新增，**14/14**。这是静止与摊开的两个取样姿态的纯视觉复查，不是全时段物理或碰撞验收。
- 独立中立手指专项 49/49，原有十一套相关 Godot 回归 **417/417**（合计 466/466），无引擎错误或警告；运行器单元测试 22/22。预导入仍有原嵌套测试工程提示。
- 图由官方 Godot 4.7.2 实际导出的蒙皮模型，使用 Blender 4.3.2 Cycles CPU 48 样本、相同灯光和对应机位比较；非 Windows 实机、不是实时帧率测试。未重新生成原模型或采用外来动捕数据。

## 复现

```sh
# 新专项独立运行，只检查这段中立美术动画。
godot --headless --path . res://tests/visuals/test_neutral_digits.tscn
# 上下版各自使用同一专项脚本导出到预建目录。
godot --headless --path . res://tests/visuals/test_neutral_digits.tscn -- /absolute/after
python tools/art/check_neutral_digits_export.py /absolute/before /absolute/after
blender -b --python-exit-code 1 --python tools/art/check_neutral_digits_surfaces.py -- /absolute/before /absolute/after
blender -b --python-exit-code 1 --python tools/art/render_neutral_digits.py -- /absolute/after /absolute/after
python tools/art/compose_neutral_digits.py /absolute/before /absolute/after docs/qa/neutral-digits-preview.jpg
python tests/run_regression.py --godot /path/to/godot --suites neutral_rest greeting_study portrait_exhibit portrait_orbit portrait_studio_lights portrait_framing portrait_glance portrait_smile neutral_blink character_fabric compile
```

参考：[Godot Animation 的旋转轨道](https://docs.godotengine.org/en/stable/classes/class_animation.html)、[Godot Skeleton3D 的姿态与 rest pose 坐标](https://docs.godotengine.org/en/stable/classes/class_skeleton3d.html)。回到[自然站姿的原始呼吸研究](neutral-rest.md)。
