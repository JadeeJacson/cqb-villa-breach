# 写实泵动霰弹枪 V1 · QA

## 基线

- 父提交：`8ac83613cb48bcc87c79b380e9d0c7e3a11fa422`
- 分支：`feat/weapon-shotgun-model-20261022`
- 参考：用户提供 `1000034750.jpg`、`1000034749.jpg`
- 权利口径：只取传统泵动霰弹枪的轮廓、木质/金属材质方向；截图未提交；无商标、铭文、第三方网格或贴图

## 已执行

```sh
python3 tools/art/build_realistic_shotgun.py .
python3 tools/art/validate_realistic_shotgun.py .
```

结果：

- 静态验证：16 项，失败 0
- 模块：5
- 网格：49
- 三角形：1,932
- 所有 glTF buffer 可 base64 解码且长度匹配
- POSITION / NORMAL / TEXCOORD_0 / indices 数量有效
- 法线有限且单位化
- 索引在范围内
- 未发现零面积三角形
- 合同统计与实际 glTF 一致
- 必须锚点和霰弹枪专用锚点存在
- 局部 `+X` 抛壳方向有效
- 管式弹仓与逐发提交点已声明
- 可拆盒式弹匣明确为 `not_applicable`
- AK 弹匣时间轴明确禁止

另用 Matplotlib 软件预览检查右、左、顶部、三分之四和近似第一人称轮廓。该图不是 Godot 运行时截图，不作为材质、光照、透明、近裁剪或第一人称接触验收证据。

## Godot 隔离冷导入与专项测试

使用官方 `Godot 4.7.2.stable.official.ed1daf0bf`，在 `/data/shotgun-isolated` 放入本枪新增文件、main 中的实际共享装配脚本、两款实际共享瞄具 glTF，以及最小无 autoload 工程：

```sh
godot --headless --audio-driver Dummy --path /data/shotgun-isolated \
  --editor --import --quit
godot --headless --audio-driver Dummy --path /data/shotgun-isolated \
  res://tests/verify_realistic_shotgun.tscn
```

结果：

- 冷导入：5 个本枪 glTF + 2 个共享瞄具 glTF；`ERROR` / `SCRIPT ERROR` / `Parse Error` 均为 0
- 专项测试：`REALISTIC_SHOTGUN_DONE checks=387 failures=0`
- 图形环境：headless，无实际画面
- 这是隔离依赖测试，不冒充完整仓库回归

`verify_realistic_shotgun.gd` 覆盖：

- 实际导入后的网格、三角形、UV、法线、PBR 材质
- identity 根和米制接口
- 管式弹仓无假弹匣
- 枪口、抛壳窗、泵、枪机、装填口和手部锚点
- 泵动护木跟随及复位
- 移动/缺失锚点反例
- 无瞄具、SQ01、SQ02
- 缺插槽与缺资源反例
- 逐发装填数量/时长
- 泵动达到后止点并回零

## 未验证

- Blender 4.5.3 LTS 重建、`.blend` 源文件和 Blender 法线/UV 可视检查
- 完整仓库中的 Godot 导入与回归；新增源码 `.uid` 尚未由完整工程生成
- 真实第一人称手臂、主副手接触、IK、手指与袖口穿插
- 腰射、ADS、开火、泵动、逐发装填、取消、切枪、死亡复位的运行时接线
- 枪口焰、抛壳轨迹、弹壳与枪身变换跟随
- 不同宽高比、近裁剪面、72° FOV 和 145 mm 眼距
- 基础视图与 V4 视图组合门槛
- Windows、RTX 4060、1080p/60 FPS 和最终 draw-call/LOD

## 视觉已知项

- 当前为程序化低至中面数外观候选；缺少烘焙法线、木纹贴图、边缘磨损和细分 LOD。
- 机匣和枪托轮廓已经满足传统泵动霰弹枪读形，但圆角/倒角仍需 Blender 视觉精修。
- 第一人称近距离下顶轨、机匣顶部、泵动护木和双管线可读；实际手臂遮挡尚未验证。

## 下一门槛

1. 在具备 Blender 4.5.3 LTS 的环境重建并输出可编辑 `.blend`，完成倒角、法线、UV 与原创 PBR 贴图。
2. 在 Godot 4.7.2 冷导入并运行 `verify_realistic_shotgun.tscn`。
3. 制作 shotgun 专用第一人称 view/adapter，将逐发装填和泵动事件接入现有状态机与唯一姿态写入链。
4. 基础视图与 V4 视图分别跑装填、取消、切枪、死亡复位、无/有瞄具和宽高比截图。
5. 制作人本机完成真实画面与 RTX 4060 性能验收后再考虑从 Draft 转为 Ready。