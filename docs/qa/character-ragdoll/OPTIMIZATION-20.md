# 阶段20：新人物接线契约与限定回归收口

不适配生产方块人；面向Skeleton3D新角色。独立模块已完成，正式移动动作接线仍后排。

## 新接口
- CharacterRagdoll.bind_animation_tree(tree)：校验tree.anim_player确实是当前AnimationPlayer；命中数据全部有效后，停止Tree和Player再交给物理。无效命中不会提前冻结移动动作。
- DeathPresenter.bind_weapon_releaser(callable)：新装备系统可自行脱手，不依赖V2的spine01/蒙皮枪网格命名。回调接收visual/world/root_velocity/seed，返回世界拥有的RigidBody3D或null（无武器）。只调用一次。
- `INTEGRATION-NEW-RIG.md`详述职责、固定tick最终骨姿态采样、命中区层、并行动画/IK边界及降级责任。
- 修正综合回放HUD左右标签：按当前相机视角，屏幕左侧是视觉木偶，右侧是真实源。

## 最终限定回归
12套，2104项，0失败。Godot4.7.2 / isolated Compatibility/default GodotPhysics3D，非目标GPU性能测试。

- verify_death_bindings: 14 / 0
- verify_death_registry: 91 / 0
- verify_bone_hit_zones: 92 / 0
- verify_death_pose_track: 731 / 0
- verify_supported_hit_reaction: 175 / 0
- verify_death_showcase: 68 / 0
- verify_death_presenter: 27 / 0
- verify_death_bridge_integration: 49 / 0
- verify_aftermath: 197 / 0
- verify_arm_filters: 585 / 0
- verify_weapon_drop: 54 / 0
- verify_leg_clearance: 21 / 0

可复现：`python tools/qa/run_death_systems.py --godot /path/to/godot --out /your/qa-output`。
Runner自动选择SceneTree脚本或原来的.tscn入口，并检查Godot parse/runtime ERROR，不仅看进程返回值。首次runner错误地把两个Node场景当SceneTree启动，已更正入口并完整重跑；那不是游戏代码回归失败。
最终日志与summary在 `logs/stage20/`。导入检查无SCRIPT ERROR/ERROR。新增脚本UID一并提交。

## 演示
综合场景四模式均使用实际引擎60Hz物理录制、每4步抓帧、15fps GIF：环境/八人突发/死亡状态回放/支持式局部受击。源代码直接驱动实际V2骨架，不用AI生成或重排静帧伪造运动。最终回放HUD左右已校正。

## 尚未完成 / 保留限制
- 不改并行移动动作、角色建模资产、生产Enemy/Buddy/Hitboxes/project.godot；不兼容旧方块人。
- 活人局部PhysicalBone混合、腿部失衡/恢复、重新持枪、Buddy救起等依赖状态机与动作，后排。
- 死亡轨道只为内存内资源引用；完整killcam、整局自由视角、文件格式/压缩IO/声音与事件尚未接入。
- 多尸体彼此不互撞；允许轻微皮肤/装备穿模。新支持式受击是视觉加法层，不是局部物理。
- 常态活动目标6，突发硬限12；极端超过12仍可硬截断倒地。尸体容量/TTL可能删除在视野里的尸体，生产接线时可另接视距与可见性策略。
- 当前不是全仓全绿报告。历史主ragdoll套件389项/10失败、旧arm_clearance 28项/4失败的记录未在本轮重跑/清零；本轮通过的arm_filters检查的是过滤配置而不是动态蒙皮净距。目标硬件帧时间和主线完整游戏回归待后续。
