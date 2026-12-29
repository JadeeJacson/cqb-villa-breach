extends Node
const Runtime = preload("res://scripts/world/mall_reset/mall_reset_runtime.gd")
var passed := 0
var failed := 0
func check(ok: bool, label: String) -> void:
    if ok:passed+=1;print("PASS ",label)
    else:failed+=1;push_error("FAIL "+label)
func _ready() -> void:
    var runtime := Runtime.new()
    add_child(runtime)
    await runtime.built
    check(runtime.enemies.size()==6,"six production Enemy defenders spawn after readiness")
    check(runtime.stats.get("cover_points",0)>=16,"measured physical cover points registered for production AI")
    runtime.buddy.process_mode = Node.PROCESS_MODE_DISABLED
    for i in 10:await get_tree().physics_frame
    for enemy in runtime.enemies:
        enemy.set_physics_process(false)
        enemy.set_process(false)
    var target: Enemy = runtime.enemies[-1]
    var player: Player = runtime.player
    player.set_physics_process(false)
    player.set_process(false)
    player.position = Vector3(-18,8.48,-17.25)
    for i in 4:await get_tree().physics_frame
    player.cam.look_at(target.global_position+Vector3.UP*1.1)
    # A narrow door jamb on the sight line. Moving the eye past its edge must
    # release the viewmodel without changing the player's body or consuming ammo.
    var jamb := StaticBody3D.new()
    jamb.collision_layer = 4
    var collider := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(.14,.8,.08)
    collider.shape = box
    jamb.add_child(collider)
    runtime.add_child(jamb)
    jamb.global_transform = player.cam.global_transform.translated(player.eye_forward()*.4)
    await get_tree().physics_frame
    player._update_interact_text()
    check(player.long_gun_clearance>.9,"door jamb compresses long gun")
    var origin := player.global_position
    player.rig.position.x = .24
    player._update_interact_text()
    check(player.long_gun_clearance==0.0 and player.global_position==origin,"leaning beyond edge clears gun without body motion")
    player.rig.position.x = 0.0
    jamb.queue_free()
    await get_tree().process_frame
    await get_tree().physics_frame
    player._update_interact_text()
    check(player.long_gun_clearance==0.0,"opening the line restores clearance")
    var q := PhysicsRayQueryParameters3D.create(player.eye_position(),player.eye_position()+player.eye_forward()*10,1|4|Hitboxes.LAYER)
    q.collide_with_areas = true
    var hit := runtime.get_world_3d().direct_space_state.intersect_ray(q)
    print("COMBAT_RAY origin=",player.eye_position()," dir=",player.eye_forward()," target=",target.position," hit=",hit)
    var hp := target.hp
    target.add_suppression(.25,player.global_position)
    check(target._rig.tactical.mode=="pressure" and target.hp==hp,"near miss braces without damage")
    var weapon: Weapon = player.weapon_mgr.weapons[player.weapon_mgr.current_index]
    var ammo := weapon.ammo_in_mag
    check(weapon.try_fire(0.0),"production Weapon.try_fire accepts a live round")
    check(weapon.ammo_in_mag==ammo-1,"production weapon consumes exactly one round")
    check(target.hp<hp,"real raycast/Hitboxes/Enemy damage pipeline hits 3F defender")
    check(not target._rig.tactical.active(),"direct hit hands off to flinch")
    var other: Enemy = runtime.enemies[0]
    other.add_suppression(.25,player.global_position)
    other._surrender()
    other.add_suppression(.4,player.global_position)
    check(not other._rig.tactical.active(),"surrender protects the hands from pressure")
    other.arrest()
    other.add_suppression(.5,player.global_position)
    check(other.state==Enemy.State.ARRESTED and not other._rig.tactical.active(),"restraint keeps ownership after another near miss")
    runtime.collected = 2
    check(not runtime.can_extract(runtime.anchor("mall.a.exit")),"evidence cannot bypass remaining hostiles")
    target.hp = 0
    target.is_dead = true
    target.state = Enemy.State.DEAD
    check(runtime.hostiles_remaining()==4,"dead defender excluded from remaining count")
    target.is_dead = false
    target.state = Enemy.State.SURRENDER
    check(runtime.hostiles_remaining()==5,"unrestrained surrender cannot bypass collection and arrest")
    target.state = Enemy.State.ARRESTED
    check(runtime.hostiles_remaining()==4,"only actual arrested state is counted as controlled")
    print("MALL_COMBAT passed=%d failed=%d" % [passed,failed])
    AudioManager.request_quit(0 if failed==0 else 1)
