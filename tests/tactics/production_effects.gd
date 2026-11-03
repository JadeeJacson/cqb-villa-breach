extends Node3D
## Real Player/Enemy/HUD/Throwable scripts and real physics; no actor/query mocks.
var checks := 0
var failures := 0
var enemy: Enemy
var player: Player
var hud: HUD
var grenade: Throwable

func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        print("[FAIL] ", label)

func sync() -> void:
    await get_tree().physics_frame
    await get_tree().physics_frame

func wall(at: Vector3, size: Vector3, layer_value := 1) -> StaticBody3D:
    var body := StaticBody3D.new()
    body.collision_layer = layer_value
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = size
    shape.shape = box
    body.add_child(shape)
    add_child(body)
    body.global_position = at
    return body

func reset_actors() -> void:
    enemy.hp = 1000.0
    enemy.state = Enemy.State.COMBAT
    enemy.morale = 100.0
    enemy.temper = 0
    enemy.set("_blind_timer", 0.0)
    enemy.set("_suppression", 0.0)
    player.hp = 100.0
    hud.set_flash(0.0)

func flash(at: Vector3) -> void:
    EventBus.explosion.emit(at, true)

func _ready() -> void:
    Effects.level_root = self
    player = Player.new()
    add_child(player)
    player.position = Vector3(0.5, 0, -4)
    player.cam.rotation.y = PI
    player.process_mode = Node.PROCESS_MODE_DISABLED
    enemy = Enemy.new()
    add_child(enemy)
    enemy.position = Vector3(-0.5, 0, -4)
    enemy.rotation.y = PI
    enemy.process_mode = Node.PROCESS_MODE_DISABLED
    hud = HUD.new()
    hud.player = player
    add_child(hud)
    hud.process_mode = Node.PROCESS_MODE_DISABLED
    grenade = Throwable.new()
    grenade.kind = "frag"
    add_child(grenade)
    grenade.freeze = true
    grenade.process_mode = Node.PROCESS_MODE_DISABLED
    grenade.position = Vector3(40, 40, 40)
    await sync()
    var source := Vector3(0, 0.2, 0)
    reset_actors()
    flash(source)
    check(float(enemy.get("_blind_timer")) > 0.0, "open enemy flash")
    check(hud.flash_amount() > 0.0, "open player flash")
    reset_actors()
    grenade.instigator = player
    # 2026-11-03：破片结算收敛到共享服务 ExplosionDamage（原 Throwable._frag_damage），本文件改打服务入口，断言不变。
    ExplosionDamage.apply(grenade, source, ThrowableData.spec("frag"), grenade.instigator)
    check(enemy.hp < 1000.0, "open enemy frag")
    check(player.hp < 100.0, "open player frag")
    check(enemy.last_hit_by_player, "player attribution preserved")
    var shield := wall(Vector3(0, 1.5, -2), Vector3(12, 6, 0.3))
    await sync()
    reset_actors()
    flash(source)
    check(float(enemy.get("_blind_timer")) == 0.0, "wall blocks enemy flash")
    check(is_equal_approx(enemy.morale, 100.0), "wall blocks flash morale penalty")
    check(hud.flash_amount() == 0.0, "wall blocks player flash")
    ExplosionDamage.apply(grenade, source, ThrowableData.spec("frag"), grenade.instigator)
    check(enemy.hp == 1000.0, "wall blocks enemy frag")
    check(player.hp == 100.0, "wall blocks player frag")
    shield.collision_layer = 4
    await sync()
    reset_actors()
    flash(source)
    ExplosionDamage.apply(grenade, source, ThrowableData.spec("frag"), grenade.instigator)
    check(float(enemy.get("_blind_timer")) == 0.0 and hud.flash_amount() == 0.0, "door blocks flash")
    check(enemy.hp == 1000.0 and player.hp == 100.0, "door blocks frag")
    shield.position.x = 20.0
    await sync()
    reset_actors()
    grenade.instigator = null
    ExplosionDamage.apply(grenade, source, ThrowableData.spec("frag"), grenade.instigator)
    check(enemy.hp < 1000.0 and not enemy.last_hit_by_player, "open door and unknown attribution")
    shield.position = Vector3(0, -1, 0)
    (shield.get_child(0).shape as BoxShape3D).size = Vector3(20, 0.3, 20)
    shield.collision_layer = 1
    player.position = Vector3(0.5, 0, 0)
    enemy.position = Vector3(-0.5, 0, 0)
    await sync()
    reset_actors()
    flash(Vector3(0, -2, 0))
    ExplosionDamage.apply(grenade, Vector3(0, -2, 0), ThrowableData.spec("frag"), grenade.instigator)
    check(float(enemy.get("_blind_timer")) == 0.0 and hud.flash_amount() == 0.0, "floor blocks flash at close radius")
    check(enemy.hp == 1000.0 and player.hp == 100.0, "floor blocks frag")
    # Far near-miss suppression must not pass through a solid wall either.
    enemy.position = Vector3(0, 0, -8)
    shield.position = Vector3(0, 1.5, -2)
    (shield.get_child(0).shape as BoxShape3D).size = Vector3(12, 6, 0.3)
    await sync()
    reset_actors()
    ExplosionDamage.apply(grenade, source, ThrowableData.spec("frag"), grenade.instigator)
    check(float(enemy.get("_suppression")) == 0.0, "wall blocks near-miss suppression")
    # Intact panes transmit optical flash, but cannot make the wall behind transparent.
    enemy.position = Vector3(-0.5, 0, -4)
    player.position = Vector3(0.5, 0, -4)
    shield.set_meta("glass_fx", self)
    await sync()
    reset_actors()
    flash(source)
    check(float(enemy.get("_blind_timer")) > 0.0 and hud.flash_amount() > 0.0, "registered glass transmits flash")
    var behind := wall(Vector3(0, 1.5, -3), Vector3(12, 6, 0.3))
    await sync()
    reset_actors()
    flash(source)
    check(float(enemy.get("_blind_timer")) == 0.0 and hud.flash_amount() == 0.0, "wall behind glass still blocks flash")
    behind.queue_free()
    shield.remove_meta("glass_fx")
    shield.position = Vector3(0, 0.3, -2)
    (shield.get_child(0).shape as BoxShape3D).size = Vector3(12, 0.6, 0.3)
    await sync()
    reset_actors()
    ExplosionDamage.apply(grenade, source, ThrowableData.spec("frag"), grenade.instigator)
    var open_damage := 95.0 * (1.0 - enemy.global_position.distance_to(source) / 6.5) + 12.0
    check(enemy.hp < 1000.0 and enemy.hp > 1000.0 - open_damage, "low cover attenuates actual enemy damage")
    # Actual low player camera/capsule pose, not a synthetic standing-height sample.
    shield.position = Vector3(0, 0.6, -3.6)
    (shield.get_child(0).shape as BoxShape3D).size = Vector3(12, 1.2, 0.2)
    player.rig.position.y = 0.9
    var capsule: CapsuleShape3D = player.get("_capsule_shape")
    capsule.height = 0.9
    var capsule_node: CollisionShape3D = player.get("_capsule")
    capsule_node.position.y = 0.45
    await sync()
    reset_actors()
    ExplosionDamage.apply(grenade, source, ThrowableData.spec("frag"), grenade.instigator)
    check(player.hp == 100.0, "low player pose has no phantom standing-head exposure")
    Effects.level_root = null
    print("[TACTICAL-E-PRODUCTION-DONE] checks=%d failures=%d" % [checks, failures])
    # Let real viewmodel viewport/physics resources detach before exit.
    for node in [grenade, hud, enemy, player, shield]:
        node.queue_free()
    await get_tree().process_frame
    await get_tree().process_frame
    await AudioManager.request_quit(1 if failures else 0)
