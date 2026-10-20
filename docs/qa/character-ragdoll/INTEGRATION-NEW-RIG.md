# 新人物接线契约（不适配旧方块人）

本轮工作与制作人的移动动作并行。不要改正在制作的 AnimationPlayer / AnimationTree 资源、角色资产或移动脚本来迎合实验室；在新角色控制器的稳定入口调用以下独立组件。

## 归属边界
| 调用方负责 | 本模块负责 |
|---|---|
| HP、真正致死、投降/肢体宽恕、AI、导航、活人胶囊 | 物理骨启动/稳定/定姿 |
| 移动、旋转根节点、动作/瞄准/IK调度 | 从最终骨架结果继承运动 |
| 武器伤害、命中射线、全局EventBus/任务/评分 | 生成可查询命中区与精确部位信息 |
| 选定角色资源、装备的挂点与卸下实现 | 一次性请求掉枪，跟踪其世界资源 |
| 全局回放格式、killcam镜头、声音/事件 | 死亡全骨架状态、掉枪/血泊视觉轨道与木偶 |

## 存活阶段（一次配置）
1. 使用 Skeleton3D + AnimationPlayer，调用 rag.configure(skeleton, animation_player, profile)。默认profile针对实验室V2的164骨；新骨架若改名/改骨长/增删骨，要传自己的semantic segment map，不要关闭校验。统一缩放先在DCC应用，拒绝缩放骨架。
2. 若实际由 AnimationTree 写动画，显式 rag.bind_animation_tree(tree)。会核对 tree.anim_player 确实指向同一 AnimationPlayer。死亡输入校验成功后同时停掉Tree和Player；坏输入不会提前停掉动作。
3. BoneHitZones.configure(rag, 32)，set_active(true)。32是现有命中位值；新项目接线前盘点层。物理尸体实验室还用私有位 1<<19，不能不核对就迁移成全局约定。
4. 每个固定物理tick，动作/瞄准/IK完成后 sync_pose() 再查询武器射线。Motion.capture() 保存前后两次最终骨变换，Motion.derive() 求骨速度。不要从动画播放名猜速度。
5. 可选 SupportedHitReaction 挂到Skeleton3D，排在移动动作、瞄准和IK之后。它是轻量支持式局部偏转，不是局部物理；不写根/腿。新动作系统确认modifier顺序后再启用。
6. Aftermath放关卡根下bind(rag)，Presenter挂视觉角色下；set_up(rag,visual,world,registry.budget,tail,pool_owner,callback)。visual须公开skeleton；默认V2掉枪还要求weapon_meshes。

## 武器与血泊不要双重拥有
- 默认实验室V2武器使用现有CPU蒙皮烘焙后脱手。
- 新武器/挂点系统：presenter.bind_weapon_releaser(Callable)，签名 (visual, world, root_velocity, seed) -> world-owned RigidBody3D 或 null（无武器）。实现方自己隐藏持有网格、保留世界姿态、继承运动/小幅外抛；本模块不再调用V2默认烘焙。
- 只在死亡启动成功后调用一次；重复死亡请求不会重复卸枪。返回的刚体交给DeathRegistry生命周期管理。
- 血泊若生产Effects拥有：pool_owner='external'并提供回调。实验室血泊自动禁用；不要同时调用旧的死亡Tween回调血泊。

## 真正死亡（一次切换）
先在调用方完成真正致死判断，尤其不要仅因HP到0就跳过原来的投降/宽恕规则。

```gdscript
# 在移动脚本清零速度之前，以及最后一帧最终骨姿态仍有效时：
var context = Presenter.make_context(last_root_velocity, is_head, part, impact, impulse_ns)
context['bone_motion'] = final_bone_motion # 可选；必须是完整16段世界速度图
context['seed'] = operation_seed
# impact使用 position / direction，强度是明确的N.s；缺旧数据时为0，不制造假冲量。
# 调用方暂停AI、导航、活人胶囊、外部IK/根运动写入，保留原任务/评分/全局死亡事件唯一所有权。
zones.set_active(false)
var failure = presenter.present(context)
if failure.is_empty():
    reaction.stop() # 若启用；让当前姿态先被物理接走
    registry.adopt(visual, presenter, tail)
else:
    # 调用方走自己的一次性非物理死亡兜底；不要让DEAD状态仍继续移动。
    # 本组件对无效输入不会提前停掉动画或隐藏持有武器。
    pass
```

不要再并行运行旧的倒地Tween/旧掉枪/旧血泊。AnimationTree绑定只停Tree和Player；任何自定义IK、SkeletonModifier、程序化骨写入和根移动由调用方停写。

## 生命周期与预算（阶段19更新）
DeathRegistry为scene-owned，不是autoload；默认尸体总数12/寿命120秒，资源一起回收。活动常态目标6，突发硬限12；八人短时间死亡允许峰值8，优先落地再收紧。`budget_grounded`是表现/预算定姿，不是自然休眠。超过12活动仍有硬截断降级。不要对外宣称硬限6或目标GPU性能已验证。

## 回放接入
每两个60Hz tick调用 Track.capture(...) / track.append(time,state) 即30Hz；不要重跑物理。木偶用纯视觉资源，不带Rag/命中区/导航/受击modifier。轨道目前内存内保存Mesh引用，容量360帧；不是磁盘格式或全局回放系统。动画阶段从何处开始录、跨关卡资产引用、声音/事件、压缩写盘留给统一S5。

## 依赖后排
- 新移动动作/状态机和正式角色路径确定后，再做玩家武器→新命中区→真正死亡的生产接线。
- 活人局部物理、腿部踉跄/恢复与重新持枪等动作混合后排。
- Buddy倒地/救起规则、全局killcam/整局自由回放、目标硬件性能压测后排。
- 本轮不制作旧方块人的兼容层，也不修改其生产脚本。

## 阶段21：低速死亡的轻量变化
- Presenter默认启用低速关节松弛变化。正式调用方请按“局种子 + 角色身份 + 第几次死亡事件”派生每次事件不同的整数 `context['seed']`；不要给所有人复用同一个常量。相同seed只保证抽取参数可复现，不保证跨平台物理逐位确定。
- 未传seed时，独立RNG生成临时seed，发布在death_presented的 `release_seed` 字段；不消耗全局游戏RNG。已有掉枪默认seed行为不变。若需恢复相同输入，显式把记录的release_seed作为下次context.seed；状态回放仍应使用记录骨姿态，不重跑物理。
- `context['variation']=false` 回退原关节/初始运动路径。直接调用rag.begin_death时，新的第六参数release_seed默认null，因此旧调用方不自动改变。
- 水平速度达到0.55m/s或垂直速度达到0.5m/s时禁用此变化；阈值以内连续衰减，强命中进一步压低幅度。并不是随机改变子弹方向或根速度。
- 实验室V2只在判定轴对齐足够明确时收窄髋侧向范围，不改变膝铰链/矢状屈伸。不同骨架必须重新检查semantic map、局部轴与限位；不是任意新骨架无配置即用。
- 新辅助是一次小幅等大反向角冲量，单对增加能量上界0.15J，三对最多0.45J；不是纯被动阻尼或真实神经肌肉模拟。新动作系统接入后仍需以最终姿态/速度复核观感。
