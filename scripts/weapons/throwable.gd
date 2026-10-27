class_name Throwable
extends RigidBody3D
const EffectCover = preload("res://scripts/tactics/effect_occlusion.gd")
## 投掷物：闪光弹（1.7s 起爆，致盲视野内敌人+玩家）/ 破片雷（2.1s，范围伤害）。

signal detonated(projectile: Throwable)

var instigator: Node3D = null   # 出手时绑定；敌人/搭档的破片不能记在玩家账上
var kind := "flash"              # "flash" / "frag"
var launch_dir := Vector3.ZERO

## 成就「一锅端」：单发破片雷同时击中 ≥2 名敌人的起爆次数（跨局累计，结算取快照差值）
static var multi_frag_booms := 0

var _fuse := 1.7
var _done := false
var _bounce_cd := 0.0
const GrenadeVisual = preload("res://scripts/tactics/grenade_visual.gd")


func _ready() -> void:
    collision_layer = 16
    collision_mask = 1 | 4 | 8
    mass = 0.4
    continuous_cd = true
    contact_monitor = true
    max_contacts_reported = 4

    var shape := CollisionShape3D.new()
    var s := SphereShape3D.new()
    s.radius = 0.07
    shape.shape = s
    add_child(shape)

    _fuse = 1.7 if kind == "flash" else 2.1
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
        if _frag_damage(pos) >= 2:
            multi_frag_booms += 1
    # Identity-bearing notification follows actual effects/damage, not an input tap.
    detonated.emit(self)
    queue_free()


func _frag_damage(pos: Vector3) -> int:
    var damaged := 0
    # 敌人
    for e in get_tree().get_nodes_in_group("enemies"):
        var enemy := e as Enemy
        if enemy == null or enemy.state == enemy.State.DEAD:
            continue
        var d := enemy.global_position.distance_to(pos)
        if d >= 11.0:
            continue
        var exposure := _body_exposure(pos, enemy)
        if exposure <= 0.0:
            continue
        if d < 6.5:
            enemy.take_damage((95.0 * (1.0 - d / 6.5) + 12.0) * exposure, false, pos, instigator if is_instance_valid(instigator) else null, "grenade")
            damaged += 1
        else:
            # Solid cover blocks fragments and near-miss suppression, not the sound event.
            enemy.add_suppression(0.7 * exposure, pos)
    # 玩家
    var p := get_tree().get_first_node_in_group("player") as Player
    if p != null and not p.is_dead:
        var d := p.global_position.distance_to(pos)
        if d < 5.0:
            var exposure := _body_exposure(pos, p)
            if exposure > 0.0:
                p.damage((42.0 * (1.0 - d / 5.0) + 4.0) * exposure, pos)
    return damaged


func _body_exposure(source: Vector3, actor: Node3D) -> float:
    # Sample the ACTUAL current pose. A fixed standing-head ray would damage a
    # crouching/low-peeking player or kneeling suspect through cover above their head.
    # Preserve legacy feet-based radius/falloff and attacker attribution.
    var feet := actor.global_position
    var head: Vector3 = (actor as Player).eye_position() if actor is Player else (actor as Enemy)._eye_pos()
    var result := EffectCover.sample(get_world_3d().direct_space_state, source,
        PackedVector3Array([feet.lerp(head, 0.15), feet.lerp(head, 0.6), head]))
    if not result.ok:
        push_error("Invalid grenade cover query: %s" % str(result.error))
        return 0.0
    return float(result.exposure)
