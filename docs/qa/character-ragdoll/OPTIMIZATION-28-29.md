# 阶段28–29：手榴弹距离响应 / 枪击最后一击局部强化（独立实验场）

## 用户要求与边界
- 手榴弹范围内不同距离的人物，爆炸死亡力度不同。
- 最后一击命中小腿：只对被命中的那侧小腿加大沿枪线的冲量，由关节/接触自然传递并打破支撑；不是整个人平移。
- 最后一击命中头部：放大局部冲量，并有种子的后仰/左右侧仰起始偏向。
- 躯干、大腿保持原来的冲量/落点/低速随机松弛；其他未指定部位也不额外增强。
- 可调表现倍数，当前小腿x5、头部x4是交付观感测试档，不是已接受的最终参数。
- 仅opt-in Presenter上下文和独立实验室。没有改生产Enemy/Buddy/Hitboxes、根project.godot、建模/移动动作资源；PR29继续draft、不合并。实际伤害/致死、爆炸目标查询仍由外部玩法代码负责。没有适配方块人。

## 共用入口 / 回退
新增 `scripts/characters/ragdoll/death_impact.gd` 只计算表现策略。Presenter只有收到 `context.death_effect` 才使用；不传此键，原路径保持不变。

### 枪击
```gdscript
# hit_info来自新骨架命中区。direction是 WORLD muzzle -> victim，不是反过来的法线。
var ctx = Presenter.make_context(velocity, hit_info.is_head,
    hit_info.ragdoll_part, {"position": world_hit, "direction": shot_direction}, 2.4)
ctx["seed"] = recorded_event_seed
ctx["bone_motion"] = captured_motion # 可选完整世界空间16段运动图
ctx["death_effect"] = {"kind":"gun", "shin_multiplier":5.0, "head_multiplier":4.0}
var error = presenter.present(ctx)
```
- 基础2.4 N.s示例中，小腿x5请求12 N.s；头部x4后向9.6 N.s，侧向样本另有有界横向分量。
- 精确 `shin_L/shin_R` 不会直接对大腿、骨盆或另一腿施加额外冲量。关节反作用自然传递是正常物理。
- 头部种子100/101/102演示后仰/两个侧向偏置；用私有RNG，不消耗全局随机。随机决定输入，不保证不同机器最终逐帧bit-identical。
- 配置倍率0–12。小腿新增线速度上限7m/s、头部6m/s（冲量长度/目标质量）；头部力臂上限7cm、小腿22cm，防止不可信远处落点产生夸张旋转。`impact_audit`记录请求/实加/是否限幅。
- 仅这些局部强化分支禁用旧的随机胸部横推，避免盖过最后一击方向；原膝/腰渐进松弛保留。
- x1演示是同一新局部策略中的基准，仍有上述力臂/旧胸推开关；并非宣称head/shin x1完全等同于不传death_effect的历史路径。
- 躯干/大腿及其他稳定分支严格原冲量、原world_hit、旧方向随机开关不变；增强倍数对它们不生效。对稳定部位的参数输入仍需合法。

### 爆炸
```gdscript
# 调用方先决定该人物本次是否受到致命伤；本模块不扣HP、不遍历敌人。
var ctx = Presenter.make_context(velocity, false, "chest", {}, 0.0)
ctx["seed"] = recorded_event_seed
ctx["bone_motion"] = captured_motion # 如有运动，不能先清零后再调用
ctx["death_effect"] = {
    "kind":"blast", "origin":world_explosion_origin,
    "radius":6.0, "max_impulse":260.0, "multiplier":1.0,
    "falloff":1.25, "lift":0.40, "occlusion":true
}
var error = presenter.present(ctx)
```
- 人物Skeleton世界原点到爆心的三维距离d，统一范围包络；`J=min(800,max_impulse*multiplier*(1-d/radius)^falloff)`，总请求上限800 N.s。
- 16段按质量比例分配同一个总冲量预算，不是每段各吃一份260。每段水平向外、加可调上向比例（默认0.4），以各自身体中心为冲量作用点。总请求是各段冲量长度之和；方向略有不同，净向量长度可稍小。
- 爆心正下方/方向退化时使用同种子备用水平方向，避免NaN。
- 每段爆心到身体中心作真实世界射线（solid layer1）；被墙遮住的段不施加爆炸冲量。被挡份额不重新分配。不是碎片穿透/门破坏/房间压力仿真。
- 越界返回 `outside_blast_radius`，完全遮挡返回 `blast_fully_occluded`，均不停止动画、不掉枪、不承认已present。调用方必须让实际致死规则与范围/遮挡策略一致，不要先永久删角色再忽略错误。
- 爆炸禁用普通原地死亡额外随机松弛/胸推，保留原16段运动惯性和真实关节限制。不能把这次炸起的上向冲量混淆成之前普通站立死亡禁上抛的策略。
- 武器保持原有一次性世界掉落，不额外模拟爆风对脱手武器的二次加速；血泊/尸体/武器成套生命周期沿用既有代码。

## 实验场与调参
入口 `scenes/labs/character_death_impact_showcase.tscn`。
- 环境变量 `RAGDOLL_IMPACT_GROUP=blast`（缺省）或 `gun`。
- `+/-`增减总表现gain并重启；`R`重放；`]`翻枪击页。gain为0–4，枪击实际倍率封顶12，HUD显示封顶后的值；手榴弹用同一gain作冲量倍数。
- Inspector暴露 `effect_gain`、`shin_multiplier`、`head_multiplier`。非默认档在HUD/标签可辨认；效果修改不改伤害和死亡规则。
- 爆炸同一爆心3人，水平标称1.2/3.0/5.2m，三维实际距离略大（脚底与爆心高差约11cm）。橙色射线和扩散环仅作实验室定位，爆闪/烟雾是简化占位，不是正式特效资源。
- 枪击三页：左右小腿x1/x5；头部x4三种子；躯干/大腿不强化及头部x1。每个命中都用真实世界枪线，明确核对实际命中骨骼，非伪造部位。
- 两条GIF都含站立、触发、倒地、掉枪、定姿、血泊；爆炸8s，枪击3x8s=24s。不从终态截图伪造动画，不插帧。

复现：
```sh
python tools/qa/run_death_systems.py --godot /path/to/godot --out /tmp/death-qa
# 本地有显示环境的Godot Compatibility真实渲染
python tools/qa/capture_death_impacts.py --godot /path/to/godot --group blast --out /tmp/blast
python tools/qa/capture_death_impacts.py --godot /path/to/godot --group gun --out /tmp/gun
```

## 验证与诚实边界
- 新专项186项：稳定部位原样；两侧小腿枪线方向/倍率/限速；头部私有随机/三风格；非法参数；16段质量分配/距离衰减/半径；事务拒绝不伤动画；真实遮挡墙；三段爆炸和九次精确部位真实射线完整死亡。
- 最终源代码限定19套5073项0失败（包括最终HUD/标记/审计命名版本；失败迭代录制不作为交付）。精确结果与引擎日志见logs/stage28-29。
- 冲量更大不等于最终滚得更远：关节、支撑、地面碰撞和定姿会改变终态。尤其小腿强化比较应看第一瞬间局部支撑被打掉，不以骨盆终态位移单独评分。
- `presentation_settled`是视觉定姿，不是物理自然sleep；小腿x1样本仍可能 `timeout_forced`。不保证所有头部样本最终仰躺/侧躺，不硬拉终态。
- 历史主ragdoll和动态arm_clearance失败未清零，不宣称全仓全绿/蒙皮零穿插。新效果观感场景为平地，另验实际墙体遮挡；不是新增爆炸/头腿强化在每种楼梯家具姿态上的穷尽证明。目标GPU、生产控制器/移动整合、实际手榴弹玩法未验。
