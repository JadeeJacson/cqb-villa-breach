# 长任务阶段3：可调预设、固定种子（stage33）

新增death_tuning.gd Resource：previous/current/strong三档，gun_scale/blast_multiplier分别1/2/3；当前档2仍为默认，不自动启用更强档。头/小腿基础系数仍4/5，最终受安全限幅；躯干、大腿正常响应不放大。半径、衰减、lift、爆炸总冲量、关节释放/方向偏置、settle阻尼、反馈开关、尸体TTL/数量、软硬活动预算统一配置。

严格有限数/范围/布尔/整数/未知字段/预算交叉校验，失败不部分修改。JSON version1，64KiB读取上限；保存/读取user://death-tuning.json。Resource对象可由游戏未来接口直接使用，**未接生产战斗**。

调参场景 scenes/labs/character_death_tuning_showcase.tscn：下拉三档，gun/blast倍率数值框，固定seed数值框，Restart/Save/Load。修改倍率后Restart生效；seed作为事件/对照输入独立于策略JSON（不宣称JSON包含完整事件或整个物理回放）。R重启、]切档；RAGDOLL_FIELD_GROUP切gun/blast。录制三页同姿态/同seed100/同镜头与同枪线，分离强度与随机形态差异。

新增88 checks /0 failures：所有数值非法值原子拒绝、JSON往返、三档应用、seeded响应重复一致。固定seed保证输入/计划一致，**不承诺跨引擎/跨线程/跨硬件每一帧刚体轨迹严格相同**；精确视觉回放仍用已有pose track。

完整gun/blast各24秒真实引擎对照。最终全套/压力、历史测试与性能记录留到阶段4。PR29仍draft，生产/移动/角色资产/根project.godot不变。
