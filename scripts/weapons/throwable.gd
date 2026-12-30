class_name Throwable
extends RigidBody3D
## 投掷物：闪光弹 / 破片雷。全部参数（引信/曲线/致盲/初速/库存）读
## ThrowableData 数据表；破片伤害走唯一结算 ExplosionDamage，不在此自算。

signal detonated(projectile: Throwable)

## 本体质量：_ready 里施加的 launch_dir 是冲量，真实初速 = launch_dir / MASS
## （ThrowArc 预瞄按此换算，两处必须同源）。
const MASS := 0.4

var instigator: Node3D = null   # 出手时绑定；敌人/搭档的破片不能记在玩家账上
var kind := "flash"              # ThrowableData.CATALOG 的键："flash" / "frag"
var launch_dir := Vector3.ZERO
## 正式配置入口（替代旧的外部戳写 _fuse）：add_child 之前调用，
## _ready 时 fuse_override >= 0 优先于数据表引信（炸药装置用 0.05s）。
var fuse_override := -1.0


func setup(p_kind: String, p_fuse: float = -1.0) -> void:
    kind = p_kind
    fuse_override = p_fuse


## 敌方避雷感知用：还活着（未起爆）/ 引信剩余秒数。
func is_live() -> bool:
    return not _done


func time_left() -> float:
    return _fuse

## 成就「一锅端」：单发破片雷同时击中 ≥2 名敌人的起爆次数（跨局累计，结算取快照差值）
static var multi_frag_booms := 0

var _fuse := 1.7
var _done := false
var _bounce_cd := 0.0
const GrenadeVisual = preload("res://scripts/tactics/grenade_visual.gd")
## Bot 学习 P0 遥测（只记账不参与判定）
const Telemetry = preload("res://scripts/telemetry/telemetry_recorder.gd")


func _ready() -> void:
    collision_layer = 16
    collision_mask = 1 | 4 | 8
    mass = MASS
    add_to_group("throwables")
    continuous_cd = true
    contact_monitor = true
    max_contacts_reported = 4
    # 引信只在 _integrate_forces 里倒数：落定睡着的雷会停止倒数、永不引爆
    # （实测零初速雷约 1 秒即睡）。雷必须醒着等引信走完。
    can_sleep = false

    var shape := CollisionShape3D.new()
    var s := SphereShape3D.new()
    s.radius = 0.07
    shape.shape = s
    add_child(shape)

    _fuse = fuse_override if fuse_override >= 0.0 else ThrowableData.fuse(kind)
    GrenadeVisual.build(self, kind)

    var pm := PhysicsMaterial.new()
    pm.bounce = 0.38
    pm.friction = 0.7
    physics_material_override = pm

    # 进树后施加初速（保证物理已激活）
    apply_central_impulse(launch_dir)
    apply_torque_impulse(Vector3(randf_range(-0.1, 0.1), randf_range(-0.1, 0.1), randf_range(-0.1, 0.1)))


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
    if _done:
        return
    _bounce_cd = maxf(0.0, _bounce_cd - state.get_step())
    if state.get_contact_count() > 0 and state.linear_velocity.length() > 0.8 and _bounce_cd <= 0.0:
        AudioManager.play_3d("bounce", global_position, -12.0, 1.15 if kind == "flash" else 0.9, 16.0)
        _bounce_cd = 0.12
    _fuse -= state.get_step()
    if _fuse <= 0.0:
        _done = true
        _detonate()


func _detonate() -> void:
    var pos := global_position
    Telemetry.evt("throwable", {"throwable_kind": kind, "pos": Telemetry.v3(pos), "instigator": Telemetry.actor_id(instigator), "instigator_role": Telemetry.role_of(instigator)})
    SoundBus.ping(pos, SoundBus.FLASHBANG if kind == "flash" else SoundBus.EXPLOSION,
        1.0, instigator if is_instance_valid(instigator) else null)
    if kind == "flash":
        # 带身份的通知走在实际演出之前：HUD 下一行收到 EventBus.explosion 时，
        # 要知道"刚才这颗是不是玩家自己的"（成就「亮瞎我自己」）。
        EventBus.throwable_detonated.emit(self)
        EventBus.explosion.emit(pos, true)
        AudioManager.play_3d("flash_bang", pos, 2.0, 1.0, 55.0)
        Effects.explosion(pos, true)
    else:
        EventBus.throwable_detonated.emit(self)
        EventBus.explosion.emit(pos, false)
        AudioManager.play_3d("explosion", pos, 3.0, 1.0, 80.0)
        Effects.explosion(pos, false)
        if ExplosionDamage.apply(self, pos, ThrowableData.spec("frag"),
                instigator if is_instance_valid(instigator) else null) >= 2:
            multi_frag_booms += 1
    # Identity-bearing notification follows actual effects/damage, not an input tap.
    detonated.emit(self)
    queue_free()
