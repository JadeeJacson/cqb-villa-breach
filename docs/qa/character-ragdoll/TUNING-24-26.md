# 原地多样性 / 接触保护 / 渐稳参数交接（阶段24–26）

所有参数作用在独立新角色死亡模块；不改生产方块人，不接管并行制作中的移动资源。

| 范围 | 当前默认 / 边界 | 关闭或调整 |
|---|---|---|
| 随机松弛 | release strength 1.4，有限值0.5–1.6 | presenter.present上下文传variation=false关闭随机松弛；直接begin_death时不传release_seed走旧路径 |
| 水平方向偏向 | direction_strength 2.8；请求冲量2.8–5.6N.s，实际再按中弹强度和能量预算下调 | direction_bias_enabled=false；强度允许0–4 |
| 适用条件 | 水平速度<0.55m/s、竖直绝对速度<0.5m/s；高速保留原移动惯性 | 不强行随机盖过跑动方向/强中弹 |
| 两膝分时 | 第二膝比第一膝晚0.055–0.14s；腰阻尼从1.15渐放至0.5 | staged_support_enabled=false |
| 能量界 | 默认新增线动能<=0.56J，3个相对力偶各<=0.15J；身体无向上偏向 | 强度不是保证相同位移/四方向等概率 |
| 自接触保护 | 指定非相邻手臂/躯干、对侧腿；净距<5.5cm且接近时阻70%法向接近速度，单次<=0.9N.s | contact_guard_enabled=false；不全身全对碰撞 |
| 安静定姿 | 1.6s后、躯干有支撑、代理位移<=2.5cm持续0.65s | Tail策略，不等于物理睡眠 |
| 渐稳耗能 | 线阻尼0.35→1.40、角3.0→5.5；支撑且core_speed<0.55 | tail.settle_damping_enabled=false |
| 超时 | 4s可定姿；无支撑或core_speed>0.60可延至6s，仍timeout_forced | rag.support_aware_timeout=false回旧4s；Tail.bind会启用 |
| 资源预算 | 常态active目标6、突发硬限12；尸体容量12、寿命120s | registry.configure_policy(corpse_limit, lifetime, active_target, burst_limit)；返回空串成功，否则invalid_policy且不部分写入 |
| 枪资源所有权 | Registry.adopt成功即拥有枪/尾效/角色，统一TTL/容量/场景退出清理 | 不要另开枪20s计时；独立未adopt枪仍20s |
| 血泊 | 冻结后依据最终骨架盆骨投影落地；阶面裁切、渐长 | tail.local_pool_enabled=false交给外部效果所有者，避免双份 |

## 复现
```
python tools/qa/run_death_systems.py --godot /path/to/godot --out /tmp/death-qa
python tools/qa/capture_death_release.py --godot /path/to/godot --out /tmp/death-release
python tools/qa/capture_death_environment.py --godot /path/to/godot --group environment --out /tmp/death-env
python tools/qa/capture_death_environment.py --godot /path/to/godot --group motion --out /tmp/death-motion
python tools/qa/capture_death_lifecycle.py --godot /path/to/godot --out /tmp/death-life
```
录制需可用显示/OpenGL，固定60Hz，10fps真实引擎帧。阶段24/25历史GIF有对应源码提交，使用当前代码重录会包含阶段26策略，不能拿来假称原版本逐位复现。阶段26环境工具每例延至7s以容纳6s硬尾限，历史阶段25媒体每例6s。

## 后续依赖排队
等新人物移动动作接入后，传入真正动画当前姿态/逐骨线角速度、世界速度、命中点/方向/骨区，AnimationTree停写和掉枪所有权走现有桥接。先在独立入口校准，再正式Enemy/伤害/回放/Effects接线。不提前改动作资产、root motion、Enemy/Buddy/Hitboxes或根project.godot。活人完整物理混合与恢复、目标GPU压力验收、历史蒙皮净距问题继续后排。
