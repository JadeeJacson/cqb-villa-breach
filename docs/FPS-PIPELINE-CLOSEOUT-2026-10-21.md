# 第一人称管线收口（2026-10-21）

本文是 P1–P7 + 手感增强层 + 换弹修复并入 `main` 时的收口说明。更早的设计与账：`FPS-PIPELINE-2026-10-21.md`、`FPS-PIPELINE-P3-P6-2026-10-21.md`、`FPS-WEAPON-ACTION-PLAN-2026-10-20.md`。

## 一、现在 main 里有什么

| 模块 | 位置 | 说明 |
| --- | --- | --- |
| 状态机 | `scripts/fps/core/fps_state_machine.gd` | 移动/动作/瞄准分层，打断矩阵，换弹事件驱动（弹匣就位时才结算） |
| 姿态管线 | `scripts/fps/core/fps_pose_pipeline.gd` | 每帧唯一写入者；基础姿态 → 程序化叠加 → 枪身最终变换；`gdq` 为手感增强层挂点，`gdq_gain` 为强度 |
| 导演 | `scripts/fps/fps_director.gd` | 接管 Player/WeaponManager 的第一人称表现；回退开关 `USE_FPS_PIPELINE` |
| AK + V4 手臂 | `scripts/fps/ak/`、`assets/fps/ak/hands_v4/` | 运行时修形（`fps_v4_refiner.gd`），握法/拇指/互动前推/手部动作叠加 |
| 开火表现 | `scripts/fps/fx/`、`fps/core/fps_recoil.gd`、`fps/motion/fps_bolt_cycle.gd` | 固定后坐图案、视图枪口焰/暖光/余烟、拉机柄、消音器 |
| 受击 | `scripts/fps/fx/fps_hurt*.gd`、`fps_hurt.gdshader`、`fps_hit_marker.gd` | 边缘血丝/低血量/心跳/耳鸣/死亡、命中标记 |
| S6 手感 | `surface_feel.gd`、`effects.gd`、`audio_manager.gd`、`room_acoustics.gd`、`room_reverb.gd` | 材质弹着点与命中/弹壳音、房间混响 |
| 手感增强层 | `scripts/fps/exp/fps_gdq_layers.gd` | 参照 GDQuest FPS Arms 的节奏量：视角/垂直惯性、走路叠加、开火追加后坐、空枪拒绝抖动、落地追加、扳机手指、换弹 ×1.10 |

## 二、设置项（暂停菜单右侧，自动保存）

- **枪械手感：关 / 减弱 / 标准**（`GameState.fps_feel`，默认标准）。关 = 与增强层之前逐位一致；减弱 = 增强层 50% 强度（位移线性缩放、旋转对单位四元数插值）。
- **受击画面：关 / 减弱 / 标准**（`GameState.hurt_fx`，默认标准）→ `FpsDirector.hurt_intensity`。
- 调试：游戏内 F9 临时开关增强层；环境变量 `CQB_FPS_GDQ=0` 启动即关。
- 已有：FOV、灵敏度、音量、血迹、蹲/探头触发方式。

## 三、换弹的坑（已修）

W3c 把 V4 手臂整体后移 0.22m（`ARMS_OFFSET`），而换弹展示又把枪前推 0.22m（`Timeline.LIFT.z`），手够不到弹匣口 → IK 失败 → 弹匣跟着手落到枪托侧。现为 `LIFT.z = -0.08`。
默认换弹测试用 V3 视图，测不出这类问题，所以新增 `verify_fps_reload_v4.gd`（同一套验收用 V4 视图）。**以后改手臂偏移或换弹构图，必须两个视图都跑。**

## 四、验收（沙箱 Godot 4.7.2 headless，全绿）

`fps_state` 218 / `fps_pose` 62 / `fps_director` 103 / `fps_hand_action` 849 / `fps_fx` 76 / `fps_hurt` 54 / `fps_refiner` 30 / `fps_ak` 81127 / `fps_reload` 4172 / `fps_reload_v4` 4172 / `fps_action_motion` 14646 / `fps_motion_clock` 83 / `fps_feel` 200 / `fps_gdq` 47，另有 support_profile 1755、square 1915（`.gd` 直接运行）。以上都已登记进 `tests/run_regression.py`（`.gd` 套件自动加 `--script`）。
已知红灯与本次无关：legacy `verify` 804 项中 3 项伤害射线失败、ObjectDB 退出警告（见 PR #37 说明）。

## 五、未验证（沙箱做不了）

- 真实手感、光影、4060 帧时间；软件渲染只能看构图与节奏。
- 扳机手指在真实 FOV 下与手套是否穿插；换弹弹匣插入瞬间手套穿模。
- 合成音的听感、混响量、房间分类依赖天花板碰撞体。
- 暂停菜单新按钮的实机排版（位置在右侧空位，未挪原控件）。

## 六、未做 / 下一步

- P5：手枪、霰弹、空仓换弹拉机柄 —— 等其余枪械模型。
- 近战幅度、投掷下压 —— 制作人要求暂不动。
- W3a 审计指标（手指穿透/悬空批量出图）。
- P8 余项：三把枪 × 全部状态的组合检查、4060 实机帧时间。
- 沙箱出图脚本在 `tools/sandbox/`、`tests/rec/`（含 `reload_shots.gd` 换弹逐时刻出图 + 投影诊断）。
