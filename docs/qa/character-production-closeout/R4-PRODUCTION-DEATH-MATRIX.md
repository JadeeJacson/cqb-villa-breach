# R4生产死亡衔接矩阵（受控合同，WIP）

## 输入/范围

生产运行时为#69人物代码加#73测试夹具；未改变生产脚本。新增`tests/character_gameplay/production_death_matrix.tscn`实际实例化Enemy、GameplayRig、原生16部位PhysicalBone、掉枪/音频/余波/registry。每组独立世界/地面和角色，不复活旧尸体，不从实验室替代生产适配器。

8状态：站立、蹲姿、受控行走姿态（保留真实root velocity，非完整motor路线）、放枪中、举手中、单膝阶段、双膝保持、上铐。每组明确断言/打印timeline实际phase，单膝取1.8s避开2.4s阶段边界。每状态×正/侧/背×枪击/爆炸=48组；真实take_damage→_die→presenter路径。爆炸通过生产grenade/origin分支、衰减/遮挡计划，不是把枪弹冲量换名。

## 结果

最终48 cases / 624 checks / 0 failed，exit0，无Script/Engine errors或warnings。每组实际120个physics帧（总5760），不以手动提前freeze完成。断言权威死亡、导航停止、动画/物理单写入、单次P5消费、root速度继承、impact kind、爆炸实际受力部位、初始16部位位置连续性≤原2mm、已脱手枪不复制、重复死亡幂等、有限状态及无旧root tween、清理后保留任务actor。初始位置误差最大值见机器摘要；不把这项当自然稳定、全网格角度连续或美术通过。

## 所有尝试

1. 首次新测试脚本entry类型推断Parse Error，已终止，保留first.log/disposition；不是生产缺陷或通过。
2. 第二次错误假设Skeleton父节点就是actor，animation_player引用Script Error，已终止并清理残留子进程，保留second.log/disposition。
3. 修正引用后48/576/0，完整exit0；仍缺显式phase断言且单膝时间位于边界，作为中间成绩保存。
4. 加显式phase检查、单膝移至1.8s，最终48/624/0。没有改生产代码或放宽原2mm位置门槛。

严格自然/穿透389/10、近墙完整视觉、实际枪声/身体声音听感仍未完成，不因本矩阵通过关闭。转身图形采集停滞另列恢复状态；不会把部分视频称完整。
