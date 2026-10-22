# 阶段14：统一死亡表现接口 / 正式接入准备

## 承接
阶段13已修复左右腿互穿（65f8894），本阶段继续推进统一死亡入口，而不是停止在腿部修复。实现仍在独立V2实验室；**不是已经替换生产Enemy/Buddy或命中区**。

## 读过的生产契约（只读快照）
main@567601593a3ae71ac0252fd156a3a78a17e4b32c：
- scripts/ai/enemy.gd，blob d7d3d1ab5002cb754365db5f57411004135cf75f，take_damage / _die / _finish_blood_pool及rig调用区段。
- scripts/ai/hitboxes.gd，blob bfcf9f039d01e3158a03c4c6bdf7a4ebd455381c，分部位标签与挂点规则。
正式接线前应重读最新main，不把此快照当作永久不变的接口。

发现的关键边界：现有_die会先清零velocity、停导航/判定体、用Effects掉枪、Tween旧rig、再调用Effects.death_blood，最后发enemy_died。现有命中标签是head/torso/limb_arm/limb_leg，不是物理骨名。四肢血量归零可能走投降/保命逻辑，不能仅凭HP归零就启动布娃娃。

## 已实现
- `death_presenter.gd`：只管表现，不判伤害、投降/死亡、不改ROE/评分、也不发全局EventBus。
- `make_context`保存死亡前速度，校验有限值；head标记优先；direction归一化后乘调用方明确给定冲量。旧调用没有impact/冲量时不凭空造一个大冲量。
- legacy标签映射到物理部位，limb命中按当前骨骼世界位置选最近一段和左右侧；没有改原有四肢不致命规则。
- `present`验证上下文后才停动画，连接原begin_death、原预算与独立掉枪；同实例第二次请求返回already_presented，不重复掉枪或局部开始信号。
- 血泊单一所有权：lab用原贴地血泊，external则关闭lab血泊，最终收尾时调用外部Callable一次。没有自动引用/替换生产Effects；调用方可在将来传入生产death_blood回调。
- 本地death_completed包含最终骨架snapshot及收尾元数据，供之后回放/生命周期对接，**不是完整回放系统**。
- 无效setup/context不停止动画、不隐藏枪，调用方可以继续保留旧死亡路径；不声称已做完整生产自动回退工厂。
- `ragdoll_bridge_lab.gd`与bridge_capture实际通过新presenter运行V2；没有偷偷绕回旧hit路径。

## 测试
- 新模块存在性反例：原版1项/1失败，退出1，非解析错误。
- 两套真实V2 rig的接口单位27/0：非有限输入、空impact、head、冲量方向、当前腿段、external所有权、无效请求不改活体、重复请求只一把枪/一次信号、外部血泊回调只一次、重复freeze不多生血泊。
- 七案例完整bridge集成49/0：逐例经过presenter、只一把独立掉枪、尸体冻结后姿态不变、贴地血泊、诚实结束标签。
- 原aftermath单位197/0，默认lab所有权仍兼容。
- 阶段13腿21/0、过滤585/0、live15/0、掉枪54/0是本轮较早修复后的记录，不伪称全套生产回归。旧main/arm历史失败未重跑或清零。

## 实机演示
新入口：`scenes/labs/character_ragdoll_bridge_lab.tscn`；[]切样例，R重置，Space提前中弹。
录制：`character_ragdoll_bridge_capture.tscn`，沿用RAGDOLL_CAPTURE_DIR / RAGDOLL_GIF_SAMPLE。
第三例（面向下楼背后中弹）通过统一接口录129帧/8.6秒完整过程，3.18秒presentation_settled、贴地血泊；真实Godot4.7.2/60Hz、15fps抽样，无合成动作、无剪去失败帧。中段/末帧分别检查，HUD和人物完整，双腿不再明显合并。仍有台阶支撑的抬腿和小幅皮肤接触穿插；presentation_settled不是自然物理休眠。

## 正式接线顺序（后续，不冒充已完成）
1. 正式角色适配器先提供选定Skeleton3D、AnimationPlayer、武器来源，并解决旧HumanoidRig的瞄准/蹲伏/投降/持枪接口。现有方块人不是Skeleton3D，不能硬塞进此组件。
2. 真正判定致死后，在清零velocity之前捕获context与逐骨速度；原AI/导航/胶囊/Hitboxes关闭与评分记账仍由Enemy负责。
3. 新presenter成功则跳过旧Effects.drop_prop、倒地Tween和旧血泊回调；失败走旧路径。两条路径共享唯一一次enemy_died与kill_confirm，不让presenter额外发全局事件。
4. 选择external血泊模式并传入现有Effects回调；未选定生产血泊策略前不让两套同时执行。
5. 验证原伤害/爆头/四肢保命/投降处决/任务计数与死亡前惯性；最后按地图小批量切换，保留旧实现可回退。

不改生产Enemy/Buddy/Hitbox、别墅、原V2资产、全局设置或其它Draft，阶段13/14转由后续Draft PR29承接（PR26已由制作人合并至阶段12）。源码、日志、指纹和实机GIF分阶段提交，重要数据/data。
