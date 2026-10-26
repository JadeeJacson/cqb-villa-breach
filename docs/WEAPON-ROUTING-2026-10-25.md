# 武器×动作×配件 生产路由检查表（D2 推广切片）

更新：2026-10-25。这是 D2「精选武器推广」的现状账：每把枪在生产第一人称
管线里走哪条视图/动作路径、哪些能力显式不适用。候选实验开关的语义一并记录。
不替代各模块验收记录；模型实验室通过 ≠ 生产通过。

## 生产路由矩阵（fps_director / weapon_manager 实际行为）

| 武器 id | model_kind | 生产第一人称路径 | 泵动/管式/上膛 | 显式不适用 |
| --- | --- | --- | --- | --- |
| ar15 | rifle | AK V4 视图 + `Profiles.ak()`（容量/射速/换弹倍速按 data 覆盖） | 上膛语义无 | — |
| ar_longrail | rifle | **AR 专属**：`fps_ar_profile` + snapshot 换弹 + 上膛（`ar_needs_charge`） | 上膛 ✓ | — |
| cs01 | rifle | **CS01 专属**：`fps_cs01_profile` + snapshot 换弹 + 上膛（`cs01_needs_charge`） | 上膛 ✓ | — |
| m870 | shotgun | **M870 专属**：`m870_fps_director`（泵动机、管式装填、72° 视图）——2026-10-25 起生产默认 | 泵动 ✓ 管式 ✓ | 不可换弹中途取消语义见 machine |
| m490 | sawed | 回退视图 + **折转双管呈现机**（2026-10-25：换弹走铰链开→抛空壳→合拢，`m490_break_present`，弹药结算仍整匣制；`m490_break` 套件 13 项） | 折转 ✓（呈现层） | **显式不适用**：专属手臂模型未做，暂用回退几何呈现 |
| vk9 | smg | **VK9 专属**：`fps_smg_view`（realism_v1/smg 模型 + V4 手）+ snapshot 换弹 + 上膛（`vk9_needs_charge`）——2026-10-25 起生产默认，此前是 AK 回退占位 | 上膛 ✓ | 模型自带折叠觇孔在挂附件瞄具时由视图层隐藏 |
| p17 | pistol | 手枪视图 + `PistolProfile` | ✓（滑套） | — |
| ir40 | launcher | 回退视图 + **转轮推进呈现**（2026-10-25：击发后转轮 72° 缓出换巢，`ir40_drum_present`，弹药结算仍整匣制；`ir40_drum` 套件 8 项） | 转轮逐发推进 ✓（呈现层） | **显式不适用**：肩射专属手臂模型未做，暂用回退几何呈现 |
| 匕首 | knife | 刀视图 + `KnifeProfile` | — | — |

## 推广状态账（D2 口径）

- **已推广到生产默认**：AR 长导轨、CS01（snapshot 换弹管线，随 director 按 id 路由）；
  **M870 泵动管线（本轮，2026-10-25）**——此前挂在 `CQB_M870_FPS=1` 实验开关后，
  现为生产默认，模块按 `data.id=="m870"` 自寻槽、无此枪自动放弃；
  **VK9 SMG 管线（2026-10-25 晚）**——导演按 `model_kind=="smg"` 路由到
  `fps_smg_view`（模型质量盘点截图见 `_scratch/weapon-model-review/`，
  手部动作渲染验收见 `tests/smg/render_vk9_fps.gd` 七帧）。
- **显式回退（AK 档案 + data 覆盖）**：ar15（制作人实机验收过的默认，契约断言钉着，不动）、
  m490、vk9、ir40。回退不冒充专枪动作。
- **实验开关现状**：`CQB_AR_FPS`/`CQB_CS01_FPS` 只在无存档解锁时强塞候选枪（Draft 兼容），
  与生产路由并行无害；`CQB_M870_FPS=0` 是 M870 观感 A/B 逃生口。
- **配件**：抑制器按 `apply_loadout` 能力表装配（能装的才装得上）；
  瞄具 `cs01`/`ar_longrail` 固定红点（自带镜片光学），其余走 per-gun 瞄具配置；
  **战术手电侧挂（2026-10-25）**：per-gun 装配，座=管下聚合盒（gun_kit），
  光体=SpotLight3D 挂 `_muzzle` 下（光束跟枪走、阴影关），开关每帧镜像玩家的
  flashlight_on——T 键心智模型不变。UI 左列「战术手电·<枪>」按钮配当前选中槽。
  每枪配件保存（D3）已落地：[loadout] gun_attachments，未配置的枪回落旧全局字段。

## 回归锚点

m870_action_machine 60/0、m870_fps_arms 1732/0、fps_ak 81127/0、
fps_reload/fps_reload_v4 4172/0、foundation 110/0、mission_launch 57/0、
verify 820/0（全量 36 套件 0 失败，`_scratch/regress/goal-all-final`）。
**VK9 管线（2026-10-25 晚）**：fps_vk9 97/0（`tests/smg/verify_vk9_fps.tscn`，
已注册进 run_regression.py）、生产路由冒烟 verify_vk9_route PASS；
同轮复跑 compile 121/0、fps_director 104/0、fps_state 218/0、fps_pose 62/0、
fps_hand_action 849/0、m490_break 13/0、d3_attachments 16/0、ir40_drum 8/0、
ui 31/0、verify 810/0 全绿。
