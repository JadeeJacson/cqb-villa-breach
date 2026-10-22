# 写实泵动霰弹枪 V1

## 范围与定位

本资产是 `m870` 破门槽的原创外观候选，按用户提供的两张截图提取传统木质枪托、木质护木、泵动结构、长枪管与机匣顶轨的视觉方向。未复制品牌铭文、商标、第三方网格、第三方贴图、内部机械结构或制造尺寸；参考截图不进入仓库。

该轮完成游戏外观、模块拆分、语义接口、共享瞄具挂载、管式逐发装填 profile 与静态 QA。官方 Blender 4.5.3 LTS 已完成两段倒角、硬边法线、原创木纹/金属微表面与可编辑源文件；官方 Godot 4.7.2 已在隔离工程完成冷导入和专项测试。尚未完成手臂接触、实际动作接线、游戏内画面或目标 GPU 性能验收，因此状态仍是 **精细美术/第一人称适配候选**，不是生产可用资产。

## 文件

- 运行时资产：`assets/models/weapons/realism_v1/shotgun/`
- 可重建生成器：`tools/art/build_realistic_shotgun.py`
- Blender 精修/导出：`tools/art/finalize_realistic_shotgun.py`
- Blender 五视角渲染：`tools/art/render_realistic_shotgun.py`
- 静态验证器：`tools/art/validate_realistic_shotgun.py`
- 运行时装配：`scripts/weapons/labs/realistic_shotgun_asset.gd`
- 第一人称数据：`scripts/fps/shotgun/fps_shotgun_profile.gd`
- Godot 验证入口：`tests/verify_realistic_shotgun.tscn`
- QA：`docs/qa/weapon-shotgun/README.md`

## 模型与模块

| 模块 | 内容 | 网格 | 三角形 |
| --- | --- | ---: | ---: |
| `core.gltf` | 机匣、枪管、管式弹仓、扳机护圈、抛壳窗、装填口、顶轨 | 27 | 3,888 |
| `foreend.gltf` | 可动木质泵动护木及防滑槽 | 9 | 2,160 |
| `furniture.gltf` | 木质枪托、握持颈与橡胶托底 | 4 | 592 |
| `sights.gltf` | 前珠、前准星座、后缺口 | 6 | 708 |
| `shell.gltf` | 独立 12 号外观弹壳道具 | 3 | 648 |
| **合计** |  | **49** | **7,996** |

所有 glTF 使用内嵌 buffer 与内嵌原创 PBR 微表面贴图、米制、根缩放 1；运行时轴为 `+X` 右、`+Y` 上、`-Z` 枪口。Blender 4.5.3 LTS 收口脚本会焊接生成器的面边界、应用两段游戏倒角、按 48° 拆分硬边并重新导出；可编辑 `.blend` 作为 PR 外二进制交付，避免用文本 API 伪装 Git/LFS 版本管理。

## 接口

通用锚点：

- `WPN_Body`
- `WPN_Grip_R`
- `WPN_Support_L`
- `WPN_Muzzle`
- `WPN_EjectionPort`（局部 `+X` 抛壳）
- `WPN_OpticSocket`
- `WPN_StockContact`
- `WPN_SightRear`
- `WPN_SightFront`

霰弹枪专用锚点：

- `WPN_Pump`：泵动护木活动根
- `WPN_Bolt`：可见枪机活动根
- `WPN_ShellLoadPort`：机匣底部装填口
- `WPN_ShellInsert`：单发压入提交目标
- `WPN_ShellGrip_L`：副手拿弹参考

`WPN_Magazine`、`WPN_Magwell`、`WPN_MagazineSeated`、`WPN_MagazineOut`、`WPN_MagazineGrip` 明确为 `not_applicable`：本枪使用固定管式弹仓和逐发装填，不伪造 AK/AR 弹匣接口。

## 附件

枪身自带顶轨，并提供 `WPN_OpticSocket`。共享目录中的下列状态可用：

- `none`（默认）
- `sq01_frameless`
- `sq02_thinframe`

附件根以 identity 安装；没有复制瞄具资产，也没有在 FPS 代码中增加枪械专用 `OPTIC_OFFSET`。`embedded` 不列为兼容状态，因为本资产只带机械瞄具，没有内嵌光学瞄具。

## 第一人称准备

候选参数：

- FOV：72°
- 眼距：145 mm
- ADS 时间：0.19 s
- 容量：6 发
- 泵动总时长：0.42 s
- 泵动行程：105 mm（仅游戏外观动作量，不是制造尺寸）
- 装填：进入 0.28 s；每发 0.62 s；退出 0.36 s
- 每发提交标记：`shell_insert`
- 抛壳标记：`eject`

`fps_shotgun_profile.gd` 明确禁止套用 AK 弹匣时间轴。每发装填单独提交，取消时只保留已过 `shell_insert` 的弹药变化；泵动和抛壳使用 `WPN_Pump`、`WPN_Bolt`、`WPN_EjectionPort`。

本轮没有修改 `fps_director.gd`，避免在未完成手臂视图和 Godot 回归前引入第二个枪身写入者或破坏已经验收的 AK 接管路径。正式接入时应让导演按 `model_kind == "shotgun"` 选择专用视图/adapter，继续由现有姿态管线写最终枪身变换。

## 回退

资产为新增目录和新增装配入口，没有替换当前生产 M870。删除下列新增路径即可完整回退：

- `assets/models/weapons/realism_v1/shotgun/`
- `scripts/weapons/labs/realistic_shotgun_asset.gd`
- `scripts/fps/shotgun/`
- `tests/verify_realistic_shotgun.*`
- `tools/art/*realistic_shotgun.py`
- 本说明与对应 QA 文档