extends Node3D
var checks := 0
var failures := 0
var blasts: Array[bool] = []
var noise: Array[StringName] = []
func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        print("[FAIL] ", label)
func live_grenades() -> Array[Throwable]:
    var result: Array[Throwable] = []
    for child in get_children():
        if child is Throwable and not child.is_queued_for_deletion(): result.append(child)
    return result
func _ready() -> void:
    Effects.level_root = self
    SoundBus.heard.connect(func(_pos: Vector3, _radius: float, kind: StringName, _source: Node) -> void:
        if kind in [SoundBus.FLASHBANG, SoundBus.EXPLOSION]: noise.append(kind)
    )
    EventBus.explosion.connect(func(_pos: Vector3, flash: bool) -> void: blasts.append(flash))
    var floor_body := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(80,0.2,80)
    shape.shape = box
    floor_body.add_child(shape)
    add_child(floor_body)
    floor_body.position.y = -0.1
    var player := Player.new()
    add_child(player)
    player.process_mode = Node.PROCESS_MODE_DISABLED
    var manager := player.weapon_mgr
    var initial := manager.flash_count
    var press := InputEventAction.new()
    press.action = "throw_flash"
    press.pressed = true
    manager.call("_unhandled_input", press)
    check(manager.throwing and manager.throw_phase == "prepare", "actual flash input begins prepare")
    check(manager.flash_count == initial and live_grenades().is_empty(), "prepare does not consume or duplicate live grenade")
    check(not manager.current().visible, "held throw hides weapon only during dedicated action")
    manager.call("_throw", "flash")
    check(manager.flash_count == initial, "repeated input cannot double spend")
    var ammo := manager.current().ammo_in_mag
    manager.call("_try_shoot")
    check(manager.current().ammo_in_mag == ammo, "cannot shoot during throw")
    var index := manager.current_index
    manager.call("_switch_to", 1)
    check(manager.current_index == index and int(manager.get("_swap_target")) == -1, "cannot switch weapons mid throw")
    manager.call("_tick_throw", 0.41)
    check(live_grenades().is_empty(), "no early release before 420ms")
    manager.call("_tick_throw", 0.02)
    check(live_grenades().size() == 1 and manager.flash_count == initial-1, "release creates exactly one grenade and spends once")
    var flash := live_grenades()[0]
    check(flash.instigator == player and flash.kind == "flash", "actual projectile preserves instigator and kind")
    check(flash.collision_mask == (1|4|8) and flash.continuous_cd, "actual projectile keeps continuous solid collision")
    manager.call("_tick_throw", 0.5)
    check(manager.throw_phase == "completed" and manager.current().visible, "recovery restores weapon and completes action")
    await get_tree().create_timer(2.0).timeout
    check(blasts == [true] and not is_instance_valid(flash), "physical fuse emits flash once and frees projectile")
    manager.call("_throw", "frag")
    var initial_frag := manager.frag_count
    player.is_dead = true
    manager.call("_process", 0.1)
    check(manager.throw_phase == "cancelled" and manager.throw_failure == "player_dead", "death cancels pending throw")
    check(manager.frag_count == initial_frag and live_grenades().is_empty(), "pre-release cancellation consumes nothing")
    player.is_dead = false
    var wall := StaticBody3D.new()
    var wall_shape := CollisionShape3D.new()
    var wall_box := BoxShape3D.new()
    wall_box.size = Vector3(2,3,0.1)
    wall_shape.shape = wall_box
    wall.add_child(wall_shape)
    add_child(wall)
    wall.position = Vector3(0,1.5,-0.2)
    await get_tree().physics_frame
    await get_tree().physics_frame
    manager.call("_throw", "frag")
    manager.call("_tick_throw", 0.43)
    check(live_grenades().size() == 1, "close wall permits safe release on player's side")
    var frag := live_grenades()[0]
    check(frag.global_position.z > -0.15, "close wall cannot teleport grenade through solid")
    manager.call("_tick_throw", 0.5)
    player.position = Vector3(20,0,20)
    await get_tree().create_timer(2.4).timeout
    check(blasts == [true,false] and not is_instance_valid(frag), "physical frag fuse emits once and frees projectile")
    check(noise == [SoundBus.FLASHBANG, SoundBus.EXPLOSION], "both real detonations emit exactly one existing AI-hearing event")
    manager.current().is_reloading = true
    manager.call("_throw", "flash")
    check(not manager.throwing and manager.flash_count == initial-1, "reload blocks throw without consuming inventory")
    print("[TACTICAL-E-THROW-DONE] checks=%d failures=%d" % [checks, failures])
    Effects.level_root = null
    await AudioManager.request_quit(1 if failures else 0)
