# 最新接续：阶段21低速倒地变化

PR #29继续保持draft，不合并、不改main或并行动作资源。
- 新入口 `scenes/labs/character_death_release_showcase.tscn`：原版/新版本同站姿同正面射线，三种seed完整倒地、掉枪与血泊；R换下一seed重来。
- 先读 `OPTIMIZATION-21.md` 与接线契约新增低速变化段落；13套限定回归日志见 `logs/stage21/`。
- 本轮收窄低速髋侧向张开，给膝/腰微量非对称松弛和时差，保留移动/强命中主导权。不要宣称每次随机前后倒或无穿模。
- 六参begin_death默认null兼容旧调用；Presenter默认启用，可variation=false回退。事件要给不同整数seed，缺省会生成并发布release_seed。
- PhysicalBone3D的6DOF angular_limit属性是**度**，不是PhysicsServer的弧度。不要再次把deg_to_rad结果直接写入这些属性。
- 不修改生产Enemy/Buddy/Hitboxes/project.godot/移动动作/模型资产；原先所有依赖后排规则不变。

---
## 以下为阶段20交接记录

# 最新接续：阶段15–20已完成（新角色独立模块）

当前后续PR #29，main未改；原PR26历史已合并。不要按下方历史快照误认为阶段14是最新。

- 入口：`scenes/labs/character_death_showcase.tscn`，1环境 / 2八人突发 / 3状态回放 / 4局部受击，R重启。
- 先读 `INTEGRATION-NEW-RIG.md`、`OPTIMIZATION-19.md`、`OPTIMIZATION-20.md`。
- 已做：成套生命周期/资源清理、新骨架命中区、死亡状态轨道/视觉木偶、轻量局部受击、综合实际射线死亡链、AnimationTree安全停写/自定义掉枪接口。
- 预算已更新：DeathRegistry常态目标6，突发硬限12；不要沿用“始终硬限6”的早期说明。旧严格Budget供历史实验室保留。
- 正在并行制作移动动作：不要改其动作资源/根运动/角色资产；不用适配旧方块人。正式死亡接线、活人局部物理混合与恢复动作后排。
- 最终限定回归12套2104项0失败；不是全仓全绿，历史动态净距问题未清账。
- 阶段15–20代码/日志/完整GIF均要推到远端再结束；媒体index记录源hash和恢复方法。
- 当前沙箱 `/data/cqb-ragdoll` 是局部验证项目，根project.godot是临时精简配置，禁止推送到生产。

---
## 阶段14时的历史交接快照（以下非最新状态）

