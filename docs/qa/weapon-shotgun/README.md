# 写实泵动霰弹枪 V1 · QA

## 基线

- 父提交：`8ac83613cb48bcc87c79b380e9d0c7e3a11fa422`
- 分支：`feat/weapon-shotgun-model-20261022`
- 参考：用户提供 `1000034750.jpg`、`1000034749.jpg`
- 权利口径：只取传统泵动霰弹枪的轮廓、木质/金属材质方向；截图未提交；无商标、铭文、第三方网格或贴图

## 已执行

```sh
python3 tools/art/build_realistic_shotgun.py .
blender -b --factory-startup \
  --python tools/art/finalize_realistic_shotgun.py -- \
  "$PWD" /data/weapon-qa/shotgun-blender-delivery
python3 tools/art/validate_realistic_shotgun.py .
blender -b --factory-startup \
  --python tools/art/render_realistic_shotgun.py -- \
  "$PWD" /data/weapon-qa/shotgun-blender-renders
```

结果：

- Blender：`4.5.3 LTS (67807e1800cc)`
- 两段倒角、48° 硬边拆分和原创木纹/金属微表面贴图已落到运行时 glTF
- 可编辑源文件：`realistic-shotgun-v1.blend`，2.5 MiB，作为 PR 外二进制交付
- 静态验证：18 项，失败 0
- 模块：5
- 网格：49
- 三角形：7,996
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

使用 Blender Cycles CPU 渲染右、左、顶部、三分之四和近似第一人称五个视角，逐张检查枪托、机匣、双管线、泵动护木、顶轨与机械瞄准线。画面确认倒角和材质可读，没有用纯黑、过曝或极端景深掩盖几何；但它仍是中性 Blender 资产预览，不是 Godot 游戏内、手臂接触或目标显卡验收。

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

- 完整仓库中的 Godot 导入与回归；新增源码 `.uid` 尚未由完整工程生成
- 真实第一人称手臂、主副手接触、IK、手指与袖口穿插
- 腰射、ADS、开火、泵动、逐发装填、取消、切枪、死亡复位的运行时接线
- 枪口焰、抛壳轨迹、弹壳与枪身变换跟随
- 不同宽高比、近裁剪面、72° FOV 和 145 mm 眼距
- 基础视图与 V4 视图组合门槛
- Windows、RTX 4060、1080p/60 FPS 和最终 draw-call/LOD

## 视觉已知项

- 当前是 7,996 三角形精细游戏候选，不是电影级高模；倒角、硬边法线和原创木纹/金属贴图已完成。
- 机匣、枪托、护木和长枪管轮廓与参考方向一致，但没有复制商标、铭文或现实内部机械。
- Blender 五视角确认顶轨、机匣顶部、泵动护木和双管线可读；实际游戏手臂遮挡尚未验证。
- 尚未制作独立烘焙高模法线、远距离 LOD、边缘磨损 mask 或目标平台 draw-call 优化。

## 下一门槛

1. 制作 shotgun 专用第一人称 view/adapter，将逐发装填和泵动事件接入现有状态机与唯一姿态写入链。
2. 基础视图与 V4 视图分别跑装填、取消、切枪、死亡复位、无/有瞄具和宽高比截图。
3. 在完整仓库生成 UID 并运行受影响的 FPS/武器回归。
4. 制作人本机完成真实 Godot 画面与 RTX 4060 性能验收后再考虑从 Draft 转为 Ready。