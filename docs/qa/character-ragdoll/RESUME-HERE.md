# 最新接续：阶段24–26已完成并推送（长任务前三步）

PR29仍draft，不合并，不改main。先读OPTIMIZATION-24.md、OPTIMIZATION-25.md、OPTIMIZATION-26.md和TUNING-24-26.md。

1. 原地随机加强与分时松弛：direction_strength=2.8，第二膝延迟，腰渐释放；真实惯性优先，水平/角能量受限。代码27676e0。
2. 接触前耗能和7种完整环境/移动案例：代理碰撞保护减少而非清零穿模。代码8adcddd。
3. 支撑感知渐稳与超时、尸体/枪/血泊统一所有权/TTL、6软目标12硬上限、完整8人回收演示。代码33da076。

最终限定17套4819项0失败；不是生产全仓全绿。仍有timeout_forced和短暂轻微穿模，历史主ragdoll与动态arm_clearance失败未清账，目标GPU未验。35条GIF索引保留全部历史，使用gifs/restore.py校验还原；最新4条完整序列均有源提交/日志/sha256。

下一步等用户实际观感：是否倒下方向变化够不够、楼梯腿臂接触是否可接受、最后停稳是否突兀。新移动动作制作并行：正式动画姿态/逐骨惯性/Enemy命中接线等依赖继续后排，不再适配旧方块人，不动动作资产/root motion/Enemy/Buddy/Hitboxes。不要把9s演示TTL当生产值，默认120s。不要擅自合并。

沙箱当前/data/cqb-stage26是局部验证副本；/data/cqb-stage25、/data/cqb-ragdoll分别保存历史25/24源码。根project.godot是临时精简Compatibility配置，绝不可推送。

---
## 较早交接（历史保留，以下非最新状态）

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

