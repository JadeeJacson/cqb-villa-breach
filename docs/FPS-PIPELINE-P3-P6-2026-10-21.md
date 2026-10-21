# 第一人称管线账 · 续（W4–W6、P6，2026-10-21）

接 `FPS-PIPELINE-2026-10-21.md`。栈：#43（P1/P2）→ #45（P2.5 + P4 + P6）。

**勘误**：上一份 P2 表里“姿态管线”一栏写了“ADS 呼吸/移动摆动”，实际没有这两层（ADS 时枪身只有后坐、受击、落地等叠加）。

## 新增模块
| 文件 | 作用 |
|---|---|
| `scripts/fps/core/fps_recoil.gd` | 固定后坐图案（纯函数）：竖直稳定、水平 16 发周期且和为 0 |
| `scripts/fps/motion/fps_bolt_cycle.gd` | 拉机柄往复（后退 3cm，0.03s 出 / 0.055s 回） |
| `scripts/fps/fx/fps_muzzle_fx.gd` + `fps_flash/puff.gdshader` | 视图侧枪口焰、仅视图层的暖光、池化余烟 |
| `scripts/fps/fx/fps_hurt_model.gd` | 受击画面数值模型（纯逻辑）：脉冲、低血量、心跳、耳鸣低通、死亡、强度开关、方向 |
| `scripts/fps/fx/fps_hurt.gdshader` | 全屏后处理：边缘血管 + 血色暗角 + 红闪 + 去色；中心 r<0.40~0.58 不画，不挡准星/红点 |
| `scripts/fps/fx/fps_hurt_fx.gd` | CanvasLayer（layer 40，低于 HUD）：把模型输出写进着色器；无事可画时整层隐藏；Master 总线低通，退出树恢复 |
| `tests/verify_fps_fx.*` / `tests/verify_fps_hurt.*` | headless 回归（47 / 54 项） |

## 受击画面（P6）规则
- 每次 `player_damaged`：脉冲 +伤害/45（封顶 1，约 1.3s 退完）、红闪 0.14s、血丝偏向来袭一侧；单次伤害 ≥25 触发耳鸣（Master 低通 1200Hz 压 0.35s，再约 1.1s 放开）。
- 血量比例 <50% 进入低血量：血丝常驻、去色/暗角随血量加深，心跳双击节奏 1.1–2.1Hz，≤15% 最强；死亡血丝拉满。
- 不依赖是否接管：拿手枪/霰弹挨打也有画面（导演在 `_on_player_damaged` 里先喂画面层再判断接管）。
- 设置接口：`FpsDirector.hurt_intensity`（0..1，0 = 全关，含耳鸣）、`hurt.audio_enabled`、`hurt.max_hp`。
- 尚未做：命中标记/低血量心跳音频（仓库没有对应素材键）；HUD 现有方向指示与 PostFX 暗角可能与本层叠加，需实机核对。

## 沙箱工具（入库，不影响游戏）
`tools/sandbox/{setup_render,act,fire,hurt}.sh` + `tests/rec/{action,fire,hurt}_shots.*`：软件渲染（Xvfb + lavapipe）逐帧出图，只判构图与形态，质感/亮度/手感以本机 F6 为准。
