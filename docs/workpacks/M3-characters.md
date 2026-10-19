# M3 人物与动作（大纲 ⬜ —— 开工前由认领 agent 先把本包细化成同 M2 粒度并经制作人确认）

**现状**（见总规划"人物并行支线"各节）：V2 人物实验室已有 164 变形骨 Skeleton3D、四链原生 IK、站定重心（PR #6）、站↔蹲转换（PR #8）、动画制作基础（PR #4）。生产 Enemy/Buddy 仍用程序化 `HumanoidRig`（`scripts/ai/humanoid_rig.gd`）。资料：`docs/CHARACTER-V2-STUDY.md`、`docs/qa/character-v2-*/README.md`。

**冻结契约**（所有 M3 包共同遵守）：164 骨名/层级/rest/inverse-bind 不改；clip 命名 `<state>_<variant>`（例 `stand_to_crouch`）；动作文件放 `assets/characters/v2_<主题>/`，不改原 `assets/characters/v2`；接触门槛沿用"支撑漂移 ≤ 2 mm、离地 ≤ 2 mm、无穿地"。

| 编号 | 包 | 环境 | 依赖 | 要点 / 验收 |
| --- | --- | --- | --- | --- |
| M3-01 | 举手 ↔ 跪下 ↔ 上铐姿态转换 | 🟦（Blender -b + Godot llvmpipe 出图） | PR #8 方法 | 照 stand_crouch 的门槛/录像/逐帧 SHA 流程；举手阶段双手离开武器挂点；跪姿膝盖接触点作为额外支撑点 |
| M3-02 | 行走/转向 locomotion（含 heel-toe） | 🟦 | M3-01 方法 | 走 0.8/1.4 m/s、原地转 45/90/180；根运动策略写进契约（建议 in-place + 速度驱动）；脚滑 ≤ 2 cm/步 |
| M3-03 | 身份识别外观：队友 / 嫌犯 / 人质 / 平民 | 🟦 出图 + 🟩 夜视复核 | M2-06 暗房 | 轮廓、服装、装备、持械姿态区分；在暗房、背光、侧/背面、低照度出对比图；不依赖颜色标签 |
| M3-04 | 动画事件时间轴契约 | 🟦 | — | `data/characters/events.json`：`{clip, t, event, payload}`；一次性语义事件（grab_mag、mag_out、mag_in、bolt_release、hand_off_weapon）；与 M4-03 共用；单测防重复/漏触发（不同帧率 30/60/144 下事件各触发恰好一次） |
| M3-05 | 生产整合适配器 | 🟦 | M3-02、M3-04 | `CharacterAdapter` 接口：`set_intent(move, aim, posture)`、`play_action(id) -> handle`、`attach(slot)`、`hit_zones()`；先让 Buddy 在一个 lab 场景用 V2，旧 HumanoidRig 保留可切换；不能两个系统同时写同一骨骼 |
| M3-06 | 命中区与布娃娃 | 🟦 | M3-05 | 按骨骼生成命中盒（头/躯干/四肢），与旧 Hitboxes 结果对照；布娃娃只做死亡/倒地 |
| M3-07 | 握枪 IK 与贴肩 | 🟩 优先 | M4-01 锚点 | 之前未通过的项，单独做；以卡宾 v1 的 10 个锚点为准 |

**细化时必须写清**：每个 clip 的帧数与关键姿态表、接触点表、出图机位、录像规格、反例（缺 clip/错 inverse-bind/缺模块）。
