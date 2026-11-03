# 武器×动作×配件 生产路由检查表（D2 推广切片）

更新：2026-11-03（SCAR-L 注册后）。正式枪表为十二把且全部免解锁；
旧存档 `ar15→ak`、`ar_longrail→ar15` 一次性迁移（`loadout.id_version`）。
抑制器与三倍镜仍按战绩解锁，枪械不再有任何门槛。模型实验室通过 ≠ 生产通过。

## 生产路由矩阵（fps_director / m870_fps_director 实际行为）

| 武器 id | model_kind | 生产第一人称路径 | 装填/枪机 | 显式不适用 |
| --- | --- | --- | --- | --- |
| ak | rifle | AK V4 视图 + `Profiles.ak()`（容量/射速/换弹倍速按 data 覆盖） | 摇滚弹匣 | — |
| ar15 | rifle | **AR 专属**：`fps_ar_view`（family=ar）+ `fps_ar_profile` + snapshot 换弹 + 上膛 | 上膛 ✓ | — |
| br01 | rifle | **AR 专属**：`fps_ar_view`（family=br01）+ `fps_ar_profile` | 上膛 ✓ | — |
| qbz | rifle | **AR 专属**：`fps_ar_view`（family=qbz）+ `fps_ar_profile`；realism_v1/qbz 自带翻起式机械瞄具 + 嵌入折射镜 | 上膛 ✓ | 视图只支持 sq01 系附件镜 |
| scar_l | rifle | AK V4 视图 + `Profiles.ak()`（容量/射速/换弹倍速按 data 覆盖，与 ak 同路） | 摇滚弹匣 | scar_l_v1 世界模型是 NPC 级单文件资产（无 WPN 锚点/模块），不进 AR 专属视图 |
| cs01 | smg | **CS01 专属**：`fps_cs01_profile` + snapshot 换弹 + 上膛 | 上膛 ✓ | — |
| vk9 | smg | **VK9 专属**：`fps_smg_view`（realism_v1/smg 模型 + V4 手）+ snapshot 换弹 + 上膛 | 上膛 ✓ | 挂附件瞄具时隐藏自带觇孔 |
| m870 | shotgun | **M870 专属**：`m870_fps_director`（泵动机、管式装填、64°→72° 视图） | 泵动 ✓ 管式 ✓ | — |
| m870_realism | shotgun | **M870 专属**：`realism_m870_model` 适配器 + 同一导演/视图，带 hip/ads 呈现偏移 | 泵动 ✓ 管式 ✓ | 与 m870_user 为两套独立美术 |
| m490 | sawed | **特殊视图**：`fps_special_view`（family=m490，special_v1 模型 + M870 手部参考系）+ 折转铰链 | 折转 ✓ | 无独立装填手部时间轴（复用 M870 掌心参考） |
| ir40 | launcher | **特殊视图**：`fps_special_view`（family=ir40）+ 五巢转轮逐发推进 | 转轮 ✓ | 同上 |
| p17 | pistol | 手枪视图 + `PistolProfile` | 滑套 ✓ | — |
| 匕首 | knife | 刀视图 + `KnifeProfile` | — | — |

## 口径与解锁

- 枪械选择：`GameState.gun_choices()` 返回槽内全部 id（7/3/2），`gun_id()` 只校验目录与槽位。
- 存档迁移：`loadout.id_version < 1` 时执行一次 id 与 per-gun 配件键迁移；新版本号写入后不再迁移。
- `UNLOCKS` 只保留 suppressor / scope；结算不再产出枪械解锁。
- 瞄具：ar15 / br01 / qbz / cs01 / m490 / ir40 固定红点（视图只支持 sq01 系）；ak / scar_l / vk9 / p17 / m870 / m870_realism 走 per-gun 配置（红点或三倍镜）。
- 机械瞄具：`realistic_weapon_asset.set_optic()` 在挂附件瞄具时隐藏 `*Sight*` 网格，`none`/`embedded` 时恢复；判据在 `tests/ar/verify_ar_fps.gd` 与 `tests/smg/verify_vk9_fps.gd`。

## 通用运动层

- 镜头滞后、走步、起跳/落地、受击等上层反馈：`fps_pose_pipeline` + `fps_gdq_layers`。
- FpsDirector 管理的九种视图天然共享；M870 导演已补 `yaw_rate/pitch_rate/vy` 输入与 `on_jump/on_land` 事件，并跟随 `GameState.fps_feel` 开关 GDQ 层。
- 各枪装填/枪机动作保持差异：AK 摇滚弹匣、AR/BR01/QBZ/CS01/VK9 直插+上膛、M870 泵动逐发、M490 折转、IR40 转轮、P17 滑套。

## 回归锚点

`unified_arsenal` 48 项（十二枪路由/接触/三槽切换/存档迁移）、`fps_ar` 97、`fps_cs01` 97、
`fps_vk9` 97、`m870_fps_arms` 1732、`m870_action_machine` 60、`m490_break` 13、`ir40_drum` 8、
`d3_attachments` 16、`verify` 824、快速四件套 319。资产侧 `verify_realistic_weapons` 7462 项
（含 qbz 装配/瞄具互斥/机械瞄具开关）、`content_hub/verify_roster` 59 项（Z 键切 QBZ）。逐枪同构图实拍：
`tests/render_unified_arsenal.tscn`（输出在工程外 `_scratch/weapon-unified-visual-*`）。
