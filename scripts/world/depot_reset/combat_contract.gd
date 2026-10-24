extends Node
## Scripted real weapon/AI damage chain. Not blind-play or balance acceptance.
var checks := 0
var failures: Array[String] = []
func check(ok: bool,label: String) -> void:
    checks += 1
    if not ok:
        failures.append(label)
        push_error("DEPOT_COMBAT "+label)

func run(host) -> void:
    host.director.set_process(false)
    var enemies := get_tree().get_nodes_in_group("enemies")
    for enemy in enemies:
        enemy.set_physics_process(false)
    for buddy in get_tree().get_nodes_in_group("buddies"):
        buddy.set_physics_process(false)
    var target := enemies[0] as Enemy
    target.position = Vector3(-13,.06,7.7)
    host.player.position = Vector3(-13,.06,11.5)
    var start_hp := target.hp
    var start_ammo: int = host.player.weapon_mgr.current().ammo_in_mag
    Input.action_press("aim")
    Input.action_press("fire")
    for frame in range(300):
        var direction: Vector3 = target.position+Vector3(0,1.25,0)-host.player.cam.global_position
        host.player._yaw = atan2(-direction.x,-direction.z)
        host.player._pitch = atan2(direction.y,Vector2(direction.x,direction.z).length())
        await get_tree().physics_frame
        if target.is_dead:
            break
    Input.action_release("fire")
    Input.action_release("aim")
    check(host.player.weapon_mgr.current().ammo_in_mag<start_ammo,"real input consumes actual magazine")
    check(host.gm.shots_fired>0 and host.gm.shots_hit>0,"original ballistic shot/hit stats")
    check(target.hp<start_hp,"original bullet damages original Enemy")
    check(target.is_dead and host.gm.kills==1,"original enemy death updates manager")
    # Reverse direction: an actual enemy can hit the actual player in this geometry.
    var shooter := enemies[2] as Enemy
    # Return-fire encounter is inside receiving: a retreating marksman at the
    # dock threshold may legitimately break LOS behind the exterior wall.
    host.player.position = Vector3(-13,.06,8.9)
    shooter.position = Vector3(-13,.06,5.4)
    # Fixture relocation must relocate its defended post as well; otherwise the
    # original AI correctly returns to its old room rather than fighting here.
    shooter.patrol_points.clear()
    shooter.patrol_points.append(shooter.position)
    shooter._post_set = true
    shooter.home_yaw = PI
    shooter._face_timer = 0
    # Intro grace is a spawn protection clock, not a sight/damage substitute.
    # This relocated encounter begins after that protection window.
    shooter._grace = 0
    shooter.rotation.y = PI
    shooter._player = host.player
    shooter.target = host.player
    shooter._enter_combat(false)
    shooter.set_physics_process(true)
    var hp_before: float = host.player.hp
    print("DEPOT_SHOOTER_START ",shooter.position," player=",host.player.position," home=",shooter._home()," eye=",shooter._eye_pos()," gaze=",shooter._rig.gaze_forward())
    for frame in range(900):
        await get_tree().physics_frame
        if frame in [12,60,180]:
            print("DEPOT_SHOOTER_FRAME ",frame," pos=",shooter.position," player=",host.player.position," state=",shooter.state," home=",shooter._home()," los=",shooter._has_los," face=",shooter._face_pos," grace=",shooter._grace," eye=",shooter._eye_pos()," gaze=",shooter._rig.gaze_forward())
        if host.player.hp<hp_before:
            break
    if host.player.hp>=hp_before:
        print("DEPOT_SHOOTER_DIAG state=",shooter.state," pos=",shooter.position," target=",shooter._tgt()," sees=",shooter._can_see_node(host.player)," los=",shooter._has_los," aligned=",shooter._rig.weapon_aligned(host.player.eye_position())," morale=",shooter.morale)
    check(host.player.hp<hp_before,"original enemy perception/aim/fire damages Player")
    check(host.gm.is_running,"single casualty cannot complete full depot mission")
    print("DEPOT_COMBAT_CONTRACT checks=",checks," failures=",failures.size())
    print(JSON.stringify({"checks":checks,"failures":failures,"scope":"Scripted real input, magazine, ray/hitbox damage, enemy death, enemy return fire; no combat pacing or blind-play acceptance."}))
    get_tree().quit(0 if failures.is_empty() else 2)
