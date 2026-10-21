# 最新：阶段34 / 长任务阶段4

源码 `f418df70e0ad41e586622dc255d75110f252a0bc`；见 PHASE-4.md 与 logs/stage34。真实引擎完整录制，保留所有旧媒体。PR29仍draft未合并，生产/角色资产/新移动动作不变。视觉定姿不是自然sleep，历史皮肤净距遗留和目标GPU未验边界不变。

---
# 最新：阶段33 / 长任务阶段3

源码 `f3ca2908907a90bf5c00a5addf852d951c013dfc`；见 PHASE-3.md 与 logs/stage33。真实引擎完整录制，保留所有旧媒体。PR29仍draft未合并，生产/角色资产/新移动动作不变。视觉定姿不是自然sleep，历史皮肤净距遗留和目标GPU未验边界不变。

---
# 最新：阶段32 / 长任务阶段2

源码 `daa76d2288ff124fb2ee574302f06240a8c91ebc`；见 PHASE-2.md 与 logs/stage32。真实引擎完整录制，保留所有旧媒体。PR29仍draft未合并，生产/角色资产/新移动动作不变。视觉定姿不是自然sleep，历史皮肤净距遗留和目标GPU未验边界不变。

---
# 最新：阶段31 / 长任务阶段1

源码 `630ea2620fef249251c68c6b0646934317a55c58`；见 PHASE-1.md 与 logs/stage31。真实引擎完整录制，保留所有旧媒体。PR29仍draft未合并，生产/角色资产/新移动动作不变。视觉定姿不是自然sleep，历史皮肤净距遗留和目标GPU未验边界不变。

---
# 最新：阶段30，已按用户反馈把枪击/爆炸再乘2

源码b499a3c；当前/data/cqb-stage30，最终19套5155项0失败（新专项268）。先读OPTIMIZATION-30.md。上阶段完整gun局部冲量先旧限幅，再response_scale2，头部侧向与后向同倍增，不改随机形状；最终局部delta-v上限头12/小腿14m/s，避免旧7m/s截掉默认24N.s小腿请求。默认等效shin10/head8；稳定躯干、大腿、实验x1基准不增强。blastmultiplier默认2，原半径/衰减/遮挡/lift不变。与实测旧档比较逐分量2倍的断言已通过。

有效媒体/日志在/data/cqb-qa/ragdoll/stage30/verified-blast、verified-gun、final-verified；blast/gun及final目录是失败迭代，不能交付。两条完整8秒/24秒GIF与41条索引已推送，原39条保留。gain默认2、+/-可调；传response_scale1或blastmultiplier1回到上阶段，别同时把基础shin/head5/4改10/8再乘2。

用户尚未验收本档。PR29继续draft未合并，不碰新移动/角色资产/生产Enemy/Buddy/Hitboxes/根project.godot；历史ragdoll/arm_clearance失败与目标GPU未验边界不变。下一步等实际观感。

---
## 阶段28–29及更早交接（历史保留）

# 最新接续：阶段28–29已完成

用户要求手榴弹不同距离炸死效果，以及最后枪击小腿/头部对死亡布娃娃更明显，倍率看效果定。已完成独立实验场，源代码260f6c4，19套5073项0失败。

先看OPTIMIZATION-28-29.md。新增death_impact.gd，由Presenter context.death_effect显式启用；缺省完全旧路径。gun小腿x5沿枪线只打该段；headx4有种子后/左右偏向；torso/thigh保持原冲量和旧松弛。倍数0–12，小腿/头部局部delta-v限7/6m/s。blast默认radius6m,max260N.s,falloff1.25,lift0.4；总预算按80kg分配16段，真实solid-layer1遮挡，越界/全挡事务拒绝。保留原运动；爆炸不另加站立随机胸推。武器只是既有世界脱手，不额外模拟爆风。

入口character_death_impact_showcase.tscn，环境RAGDOLL_IMPACT_GROUP=blast或gun；+/-调gain，R重播，]换枪击页。Inspector暴露gain/shin/head倍率。完整8秒爆炸和24秒枪击GIF已入39条索引，原37保留。用户尚未验收当前强度，不能把5倍/4倍当最终定稿。

当前/data/cqb-stage28包含本轮最终源代码（两阶段合并开发）。有效媒体/日志只用/data/cqb-qa/ragdoll/stage28/verified-blast、verified-gun、final-verified；preview/final/publish等是迭代，有一次HUD不支持%g已修为%.1f且整套重跑，不能交付旧失败录制。根project.godot是本地临时精简工程，不可推送。

新模块不扣HP/不遍历敌人，只做致死表现；生产Enemy/Buddy/Hitboxes、角色/移动资源不改，PR29继续draft不合并。不要适配旧方块人。仍有视觉定姿和timeout_forced，不冒充自然sleep；历史主ragdoll与arm_clearance失败未清零，目标GPU与新效果全复杂场景未验。下一步听用户对近距离爆炸力度、头腿倍数/侧向幅度的实际观感。

---
## 阶段27及更早交接（历史保留）

# 最新接续：阶段27已完成并推送

用户发现楼梯手臂似乎消失，要求弹挂具备对手臂的碰撞厚度。本阶段已补三叶胸前袋体复合胶囊，扩大袖子/手套包络，并沿肩袖端延伸4cm。16刚体/80kg不变，无姿态硬拉或强行前景渲染。前臂/手掌有真实chest自碰撞；上臂/chest肩相邻对仍解算排除，只对装备形状施加耗能保护。

代码569bbe8，最终限定18套4887项0失败；HUD构图调整后68项复验0失败。采样必须使用rag._resolved_pose实际物理姿态，不可直接把活动中的get_bone_global_pose当作物理姿态。两个楼梯样本均142个袖子/手套顶点稀疏采样，开关探针入阶峰值约3.49/4.33cm→1.98/1.37cm，仍有轻微穿模，不是全蒙皮证明。部分手臂确实只是被身体/装备/台阶遮住，不应该强行把它们始终画到前面。

先读OPTIMIZATION-27.md；新入口character_death_stair_arm_showcase.tscn，capture_stair_arms.py可加--diagnostic（左橙右青显式透视）、--baseline（旧包络）。两条完整14s真实GIF和37条索引已归档。PR29仍draft/未合并，生产与并行移动资源继续不动。历史主ragdoll/动态arm_clearance失败未清账，目标GPU未验。

/data/cqb-stage27为本次独立副本；根project.godot临时精简配置绝不可推送。下一步等用户实际观感，不擅自合并。

---
## 阶段26及更早交接（以下非最新）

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

