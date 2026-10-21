# 阶段26：支撑感知渐稳、整组资源所有权和可调策略

长任务第3步，仍是新角色独立实验室，不是生产Enemy/新移动动画接线。

## 实现
- quiet检测覆盖胶囊端点外沿和盒体八角，不再漏掉脚部盒体；参考姿势位移门槛2.5cm、最早死亡后1.6s、持续安静0.65s。pelvis/abdomen/chest之一有近地射线支撑才允许presentation_settled，手指或脚碰地不再单独认证躯干支撑。此处是碰撞代理采样，不是全部蒙皮顶点。
- 有支撑且躯干速度<0.55m/s时，按安静进度缓增线阻尼0.35→1.40、角阻尼3.0→5.5；再次移动或失去支撑恢复低值。没有拉骨骼位置/转角或预设终姿。关闭settle_damping_enabled可比较或回退。
- Tail.bind显式启用support_aware_timeout。旧4s到期时，未支撑或躯干速度>0.60m/s可以续算，最多6s；最后仍明确标timeout_forced，而非自然睡眠。未绑定Tail的旧独立路径维持4s。极端6s仍在空中的尸体可能强制定姿，这是已知硬预算边界；不会凭空造地面血泊。
- 软预算6只优先回收已低速、有躯干支撑、头盆高度差<=0.38m的落地尸体；允许短暂8个甚至12个活跃，超过12仍有明确budget_forced兜底，不承诺任意爆发下都完整仿真。
- gun.registry_owned由Registry.adopt设置，整组尸体/枪/血泊统一由场景寿命和容量回收；不再发生尸体120s、枪20s先独立消失的错配。未交给Registry的独立枪仍保留20s旧TTL。枪反弹系数0.08→0.025，身体随机扰动仍无向上推力（枪自身掉落一直有小向上释放速度，二者不同）。
- configure_policy原子校验corpse_limit/lifetime/active_target/burst_limit，snapshot新增武器和血泊计数，旧字段保留。此snapshot是诊断计数，不替代DeathPoseTrack的回放格式。
- 安静输入、时间步和血泊锚点拒绝非有限值。清理时检查已释放Skeleton，重复清理仍安全。

## 验证和完整效果
新增verify_death_lifecycle专项39项：非法配置无部分写入、非法/无支撑姿势不能假稳定、owned枪不受旧20s计时删除、独立枪旧TTL保留、胶囊/盒体采样、200m高空4s不提前冻结与6s明确兜底、实际世界射线的双人渐稳及8人整组TTL回收。

character_death_lifecycle_showcase.tscn：按1双人（左settle damping OFF、右ON，同seed502）；按2八人突发；R重启。完整20秒200帧：双人7s + 多人13s。示范TTL缩短为9s便于看完整回收，常态Registry仍120s。真实Godot4.7.2/Mesa Compatibility固定60Hz，每6步取一帧10fps；无生成/插帧。

真实录制中双人都在2.783s presentation_settled，开关阻尼本例没有带来显著终姿/耗时差异，不把它宣传为大幅视觉提升。八人峰值active=8；6秒时尸体/枪/血泊各8，最终各0、active=0，孤立controller组0；两例仍走timeout_forced，不声称全部自然稳定。原帧15/45/85/135/185及编码后135帧逐张检查，HUD和人物完整、清理尾段无残留。archive为608x404/28色；聊天版768x512/96色，同步200帧。

最终限定回归17套4819项0失败，准确记录见logs/stage26/summary.json；历史主ragdoll和动态arm_clearance失败未清账。仍允许短时轻微穿模；代理门槛不是衣服装备无穿模证明。目标硬件帧率/内存压力未测试。
