# 卡宾外观样板：动画接口 carbine-v1.0

独立 AR-pattern 卡宾外观，仅一把；遵循现有 ar15 / rifle 主武器方向，无商标、第三方模型或内部机构。不替换生产枪或人物训练枪。第一检查点已有真实 Blender 源、标准 glTF 与 Godot 原生导入。

## 远端基准与实际旧数据

本片分支 `feat/weapon-model-carbine-interface` 从远端 `main b4889297e2d3ecf9ac008feb6901c4999ddc9f1f` 建立。PR #4 已合入；PR #3 不动。读取了工程规范、计划、重构账、人物研究、动画制作 QA、人物制作 README、第三方声明、旧两份枪械计划、WeaponData / GunKit / Weapon 以及实际 TrainingRifle 和主动画 glTF。

人物解剖高度 1.8m。实际 aim_idle 首样本训练枪世界 AABB 为 (0.0780001, 0.249, 0.7570002)m，前端 Z=-0.949，后端 Z=-0.192。不是由截图估算。训练枪是 wrist.R 蒙皮合并件，不能直接用于独立换匣。解算记录：`docs/qa/weapon-carbine-v1/legacy-coordinate-measurements.json`。源里的未绑定枪指向 Blender -Y，但实际导出人物/骨架转换后枪口朝 Godot -Z；不能只信人物 JSON 里的 Blender +Y 标签。新独立模型明确采用下面的轴向，不改旧资产。

## 单位、原点与命名

- 1 Blender unit = 1m，源 Z 向上、+Y 朝枪口、+X 右。glTF / Godot +Y 上、-Z 前、+X 右。导出使用 export_yup=True。
- 导出原点为握把几何中心；WPN_Carbine 根与 WPN_Body 的基准变换 identity，scale=(1,1,1)，所有网格无负缩放、单位 basis。
- WPN_Body 与 WPN_Magazine 为同级 Node3D；弹匣网格仅在 WPN_Magazine 内。保存的 Empty 随 glTF 导出为可按名查询的 Node3D（等效 Marker3D）；不依赖说明文字。
- 沿用既有按 glTF 节点名查找的方式；WPN_ 是本片新增命名空间，不改 CTRL_ / TrainingRifle / GunKit 的旧接口。

## Godot 局部锚点

下表全部 rotation quaternion (x,y,z,w)=(0,0,0,1)，scale=(1,1,1)。坐标相对表中 parent，不是角色世界坐标。手部点是接触参考，不是自动 IK 或完整手掌姿态。

| 锚点 | parent | position (m) | 语义 |
|---|---|---|---|
| `WPN_Grip_R` | `WPN_Body` | `[0.023, 0.005, 0.004]` | 右手握把外侧接触参考 |
| `WPN_Support_L` | `WPN_Body` | `[-0.027, 0.022, -0.232]` | 左手护木下侧接触参考 |
| `WPN_Magwell` | `WPN_Body` | `[0, 0.015, -0.101]` | 弹匣井口中心 |
| `WPN_MagazineSeated` | `WPN_Body` | `[0, -0.062, -0.101]` | 弹匣完全装入的 root 变换 |
| `WPN_MagazineOut` | `WPN_Body` | `[0, -0.282, -0.101]` | 直线拔出终点，非动画手势 |
| `WPN_Muzzle` | `WPN_Body` | `[0, 0.057, -0.534]` | 可见枪口最前端 |
| `WPN_StockContact` | `WPN_Body` | `[0, 0.062, 0.223]` | 枪托垫外表面 |
| `WPN_SightRear` | `WPN_Body` | `[0, 0.155, 0.075]` | 瞄具后方视线参考 |
| `WPN_SightFront` | `WPN_Body` | `[0, 0.155, -0.085]` | 同一视线前方参考 |
| `WPN_MagazineGrip` | `WPN_Magazine` | `[-0.024, -0.02, -0.01]` | 弹匣侧面抓握参考，随弹匣移动 |

弹匣装入 root position=(0,-0.062,-0.101)m、identity basis。拔出方向 Godot (0,-1,0)，0.22m 后到 (0,-0.282,-0.101)，装入为逆向。MagazineGrip 是弹匣局部坐标；不要把它当枪体世界坐标。瞄具线从 SightRear 到 SightFront 为 -Z，不提供光学零位或弹道校准。

## 外形尺寸（实际 Godot 网格测量）

| 分件 | AABB min (m) | size X/Y/Z (m) |
|---|---|---|
| `WPN_Body` | `[-0.039, -0.08, -0.534]` | `[0.078, 0.265, 0.757]` |
| `WPN_Magazine` | `[-0.0215, -0.145, -0.153464]` | `[0.043, 0.168, 0.083964]` |

48 网格 / 11,724 三角形，5 种基础 PBR 材质。18,000 三角形为本片预算，不是硬件性能成绩。外观尺寸只为游戏资产/动画使用，不是制造公差、结构参数或装配指南。

## 人物参考放置（尚未联合验收）

在实际旧 aim_idle 首帧，以 identity basis 将新 WPN_Carbine 放到人物世界 (0.145,1.479,-0.415)m，可比较原握把中心与模型尺度。这是参考摆放，不是通过的持枪姿态。`T_wrist_to_weapon = inverse(T_character_world_wrist_R) * T_character_world_weapon`，必须使用实际 Skeleton3D bone pose（已读取的样本矩阵见坐标报告），不能直接沿用旧 Hand_R 常量。

新枪体与旧训练枪并非逐字同形：弹匣更长且独立，开放瞄具/弹匣井与新护木轮廓均需人物分支重新做指部、贴肩、眼瞄和完整换弹联合验收。这里不承诺旧动作无穿插。手部锚点 v1.0 是本片模型上的固定接触点，人物控制器如何对齐单独决定。

## 接口变更规则

第一检查点发布后，不改变单位、轴、原点、尺寸包络、锚点坐标或 parent 而不更新接口版本和 PR 的「接口变更」段。局部倒角、基础材质和不改接触位置的美术精修可以继续。`interface.json` 是可读数值合同，保存节点是实际导出事实；测试同时比较二者。

## 重建与原生导入

```bash
blender --background --python-exit-code 1 --python art_sources/weapons/carbine_v1/tools/build_carbine.py
godot --headless --path /path/to/clean-project --import
godot --headless --path /path/to/clean-project res://tests/verify_carbine_asset.tscn -- --report=/path/to/native-report.json
```

干净项目仅复制本片 assets/models/weapons/carbine_v1、scripts/weapons/labs、测试与后续预览入口；project.godot 设置 gl_compatibility，无游戏 autoload。完整仓库也可运行同一测试 scene，但本片尚未执行主游戏全量。

源生成只写 `source/carbine_v1.generated.blend`，手工精修另存不带 generated 的新名。保留原 `art_sources/.gdignore`；二进制源完整 Git LFS 提交/拉取链未建立，不能称 .blend 已完整版本化。标准 UTF-8 glTF2.0，buffer 为标准 data URI；不是把其他编码伪装为运行时模型。

第一轮原生导入/验收 250 checks / 0 failures，反例包括缺资源、缺锚点、改握点和弹匣错误挂在枪体下。负例夹具有 owner 警告，原始日志保留；后续修夹具而不改模型合同。当前逐图目检和最终验收待后续记录，不用自动测试代替视觉。

## 最终资产检查点（接口 v1.0 不变）

补齐外观通风孔、托体镂空、机匣外观凹面、弹匣筋和枪管连接。护圈前缘缩回以消除已复现的拔匣相交；不移动已发布锚点、原点、装入变换或外形包络。最终 57 网格 / 13,598 三角形 / 5 PBR 材质。第一检查点的 48/11,724 作为历史保留。

源文件另开检查 343/0，含每网格闭合/正体积/无退化面、23 个真实表面拔出采样。当前交付与空源目录重建各自干净 Godot：资产 286/0、真实按键预览 25/0；门禁自检 8/0。结构门禁曾发现两块薄板倒角产生 64 个退化三角形，已修复，不放宽断言。原 owner 负例警告、碰撞失败和取景失败都留在 QA。

七张最终 Godot 图逐张目检；正侧、俯视、握持、空弹匣井、装入/拔出三四视角和瞄具线，详见 `docs/qa/weapon-carbine-v1/README.md`。只算独立外观和资产接口验收，不算人物持枪/完整换弹。

冷重建的位置/法线及有向三角面语义、节点和接口一致；等价重复顶点的原始索引选择、Blender 未使用 UV 以及访问器/缓冲分配顺序存在差异，不承诺 glTF 或 .blend 逐字节一致。无纹理引用这些 UV。艺术纹理/正式 UV、独立拉机柄/枪机及其动作、配件、LOD/生产整合仍未完成。
