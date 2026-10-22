# 阶段21：原地死亡少一点后仰劈腿与重复感

制作人反馈：站立死亡总像同一条“后仰、双腿打开”。本轮只做独立新骨架低速死亡变化，不动并行移动动作、模型资源与生产角色。

## 实现
1. 低速髋关节额外侧向张开范围收窄。当前V2原矩形侧摆约±42.43°；随机目标11–18°，按低速/命中gain与原范围混合。相同正面2.4N.s输入下实际约±18.5–23.6°。只收窄而不扩大已有范围；不锁死膝屈伸，也不瞬间改初始站姿。
2. 新DeathRelease使用独立有种子RNG。选左右腿不同的微量松弛、腰部小幅俯仰/侧倾、35–120ms启用时差。等待至少两个物理步，让PhysicalBone惯量可用，避免起步时冲量无效。
3. 用三对等大反向角冲量作轻量**表现辅助**；不向根节点添加线冲量、不改重力/质量/初始骨姿态。每对依据实时逆惯量与相对角速度压到增加角动能上界0.15J，总上界0.45J。它可以添加少量能量，**不是纯被动阻尼或真实残余肌力模拟**。
4. 水平速度>=0.55m/s或|垂直速度|>=0.5m/s返回空计划，完整保留旧物理路径；低速连续衰减，命中越强越压低变化。已有后退/横移/楼梯用例不叠加这个小辅助。
5. Presenter默认启用，显式context.seed可复现抽取参数；未传则独立RNG生成临时seed并发布到death_presented.release_seed。掉枪旧缺省seed不变。不消耗全局RNG。每个事件应派生不同seed，不能全场用同一常量。
6. context.variation=false回退。直接begin_death旧五参数调用仍默认关闭新辅助，第六参才显式启用；错误seed在停动画前拒绝。

## 观感边界
目标是减轻同一条后仰劈腿轨迹、增加细微差异，不是随机抽前/后倒动画。相同站姿、相同正面命中仍可以多数偏后倒，不为了变化而违背原有运动。新动作/真实持枪姿态接入后仍需观感校准。允许轻微皮肤/装备接触，不宣称零穿模或所有死亡都已不同。

## 实际调试与单位复核
初版碰到PhysicalBone3D没有apply_torque_impulse成员，改为PhysicsServer3D；起步直接施加时惯量尚未更新，因此延后到物理步。复核引擎SixDOFJointData::_set发现**PhysicalBone属性angular_limit_*用度，而Server内部才用弧度**，已纠正初版误换算，最终测试直接断言11–25度量级，避免用近锁死限位掩盖张腿。
初版8cm骨盆散布阈值是任意观感代理，不作为验收标准；最后自动测试仅查不同seed产生非退化不同的物理输出，真正观感逐帧审查。最终样本输出散布见日志，不等于蒙皮净距/动画多样性评分。

## 限定回归
13套 / 3124项 / 0失败。Godot4.7.2，Compatibility，默认GodotPhysics3D。

- verify_death_release: 1017 / 0
- verify_death_bindings: 14 / 0
- verify_death_registry: 91 / 0
- verify_bone_hit_zones: 92 / 0
- verify_death_pose_track: 731 / 0
- verify_supported_hit_reaction: 175 / 0
- verify_death_showcase: 68 / 0
- verify_death_presenter: 30 / 0
- verify_death_bridge_integration: 49 / 0
- verify_aftermath: 197 / 0
- verify_arm_filters: 585 / 0
- verify_weapon_drop: 54 / 0
- verify_leg_clearance: 21 / 0

新1017项包括参数同seed重复/不同seed变化、全局RNG隔离、移动门控/强命中衰减、能量上界、错误输入不停止动画、旧调用回退、实际角度范围、4个动态样本有界性/落地/定姿。新增Presenter检查包括缺省seed记录、不同事件不是固定seed。

完整最终日志/summary在logs/stage21；不是全仓全绿：早期主ragdoll389项/10失败、动态arm_clearance28项/4失败未在本轮清账。过滤检查不代表动态蒙皮净距；目标GPU与正式游戏回归未测。

## 完整演示与复现
`res://scenes/labs/character_death_release_showcase.tscn`。左原路径、右新路径；同一站姿、同一正面实际射线、同一轮两侧相同武器seed，三轮100/101/102，各6秒。R换下一个seed。每轮从持枪站立完整展示倒地/脱手/定姿/血泊，不拼静帧伪造运动。

`DISPLAY=:99 LIBGL_ALWAYS_SOFTWARE=1 python tools/qa/capture_death_release.py --godot /path/to/godot --out /fresh/output`。需Godot、可用显示环境（如Xvfb）与ffmpeg。60Hz固定物理，每6步采样，10fps/18秒。会拒绝覆盖已有原帧。两档GIF只改变分辨率/调色板，不改变时序。
GIF归档与SHA256见gifs/index.json；代码源指纹和实际场景结果见logs/stage21/capture-source-manifest.json、release-result.json。低分辨率归档640x426/40色；聊天交付768x512/96色。
