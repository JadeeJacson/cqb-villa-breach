class_name Throwable
extends RigidBody3D
## 投掷物：闪光弹（1.7s 起爆，致盲视野内敌人+玩家）/ 破片雷（2.1s，范围伤害）。

var instigator: Node3D = null   # 出手时绑定；敌人/搭档的破片不能记在玩家账上
var kind := "flash"              # "flash" / "frag"
var launch_dir := Vector3.ZERO

var _fuse := 1.7
var _done := false


func _ready() -> void:
    collision_layer = 16
    collision_mask = 1 | 4 | 8
    mass = 0.4
    continuous_cd = true
    contact_monitor = false

    var shape := CollisionShape3D.new()
    var s := SphereShape3D.new()
    s.radius = 0.07
    shape.shape = s
    add_child(shape)

    var m := MeshInstance3D.new()
    var mesh := SphereMesh.new()
    mesh.radius = 0.07
    mesh.height = 0.14
    m.mesh = mesh
    if kind == "flash":
        _fuse = 1.7
        m.material_override = Effects.mat(Color(0.75, 0.78, 0.85), Color(2.2, 2.4, 3.0), 0.4, 0.3)
    else:
        _fuse = 2.1
        m.material_override = Effects.mat(Color(0.2, 0.26, 0.16), Color(0.05, 0.08, 0.03), 0.6, 0.4)
    add_child(m)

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
    _fuse -= state.get_step()
    if _fuse <= 0.0:
        _done = true
        _detonate()


func _detonate() -> void:
    var pos := global_position
    if kind == "flash":
        EventBus.explosion.emit(pos, true)
        AudioManager.play_3d("flash_bang", pos, 2.0, 1.0, 55.0)
        Effects.explosion(pos, true)
    else:
        EventBus.explosion.emit(pos, false)
        AudioManager.play_3d("explosion", pos, 3.0, 1.0, 80.0)
        Effects.explosion(pos, false)
        _frag_damage(pos)
    queue_free()


func _frag_damage(pos: Vector3) -> void:
    # 敌人
    for e in get_tree().get_nodes_in_group("enemies"):
        var enemy := e as Enemy
        if enemy == null or enemy.state == enemy.State.DEAD:
            continue
        var d := enemy.global_position.distance_to(pos)
        if d < 6.5:
            enemy.take_damage(95.0 * (1.0 - d / 6.5) + 12.0, false, pos, instigator if is_instance_valid(instigator) else null, "grenade")
        elif d < 11.0:
            # 近失弹震撼：压制但无伤害
            enemy.add_suppression(0.7, pos)
    # 玩家
    var p := get_tree().get_first_node_in_group("player") as Player
    if p != null and not p.is_dead:
        var d := p.global_position.distance_to(pos)
        if d < 5.0:
            p.damage(42.0 * (1.0 - d / 5.0) + 4.0, pos)
