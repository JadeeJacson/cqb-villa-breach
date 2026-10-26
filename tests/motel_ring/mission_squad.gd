extends Node3D
## Full production FOLLOW brain on a continuous two-floor circuit; no combat.
## Player is a scripted input operator; no teleports after the initial spawn.
const B = preload("res://scripts/motel_ring/mission_builder.gd")
var checks: Array = []
var player: Player
var buddy: Buddy
var leader: NavigationAgent3D
var initial_buddy_hp := 0.0
func check(label: String, ok: bool, detail: Variant = null) -> void:
    checks.append({"name":label,"ok":ok,"details":detail})
    print("[MOTEL-SQUAD] ",label,": ",ok," ",detail)
func _ready() -> void:
    seed(20261024)
    GameState.mission = 2
    Engine.time_scale = 4
    Engine.physics_ticks_per_second = 240
    var built: Dictionary = await B.initialize(self)
    check("world_ready", built.ok, built)
    if built.ok:
        player = Player.new()
        player.position = B.get_player_entry_for(self)
        add_child(player)
        player.set_physics_process(false)
        buddy = preload("res://scripts/ai/villa_mission_buddy.gd").new() if "--baseline-buddy" in OS.get_cmdline_user_args() else B.make_buddy()
        buddy.position = B.get_buddy_entry_for(self)
        add_child(buddy)
        initial_buddy_hp = buddy.hp
        buddy.set_order(Buddy.Order.FOLLOW)
        leader = NavigationAgent3D.new()
        leader.path_desired_distance = .15
        leader.target_desired_distance = .15
        leader.path_height_offset = .1875
        player.add_child(leader)
        for i in 8: await get_tree().physics_frame
        for id in ["observe.court", "f2.observe.n", "f2.patrol.outer", "room.f2.n1.alcove", "objective.office", "exit.front"]:
            var result: Dictionary = await walk(B.point(self,id))
            check("follow_"+id, result.ok, result)
            if not result.ok: break
        check("standard_health_no_rescue_teleport",player.hp==100 and buddy.hp==initial_buddy_hp and not buddy.is_downed,{"player_hp":player.hp,"buddy_hp":buddy.hp})
        check("avoidance_remains_enabled",buddy._nav.avoidance_enabled)
    Input.action_release("move_forward")
    var drained: bool = await AudioManager.drain_playbacks(1000)
    check("native_audio_playbacks_retired",drained)
    var failures: int = checks.filter(func(x):return not x.ok).size()
    print("[MOTEL-SQUAD-COMPLETE] checks=",checks.size()," failures=",failures)
    AudioManager.stop_all()
    Effects.level_root = null
    for c in get_children(): c.queue_free()
    for i in 4: await get_tree().process_frame
    get_tree().quit(0 if failures==0 else 1)
func walk(target: Vector3) -> Dictionary:
    leader.target_position = target
    var walked := 0.0
    var previous := buddy.position
    var peak := 0.0
    var frames := 0
    var arrived := false
    for i in 4800:
        await get_tree().physics_frame
        frames = i+1
        if i > 0 and i % 900 == 0:
            print("[SQUAD-TRACE] player=",player.position," buddy=",buddy.position," target=",buddy._nav.target_position," next=",buddy._nav.get_next_path_position()," script=",buddy.get_script().resource_path," velocity=",buddy.velocity)
        var gap := player.position.distance_to(buddy.position)
        # 牵引判据用水平距离：楼梯腿上垂直落差是路线本身（F2 目标 y=3.3），
        # 3D 距离会把绳吃满——玩家爬到 y≈2.5 时即使横向只差 4.3m 也会 gap>5 松键，
        # 玩家冻在楼梯上等搭档、搭档等玩家动，互相死锁（2026-10-26 实测 i=518）。
        # 到达判定（gap<3.6）仍是 3D：那要求的是"真的跟到了"，不许放水。
        var gap_flat := Vector2(player.position.x-buddy.position.x,player.position.z-buddy.position.z).length()
        peak = maxf(peak,gap)
        var player_arrived := Vector2(player.position.x-target.x,player.position.z-target.z).length()<.6 and absf(player.position.y-target.y)<.5
        var dir := leader.get_next_path_position()-player.position
        dir.y = 0
        if not player_arrived and gap_flat<5.0 and dir.length()>.04:
            player._yaw = atan2(-dir.x,-dir.z)
            player.rotation.y = player._yaw
            Input.action_press("move_forward")
            for door in B.state(self).doors.values():
                if absf(door.position.y-player.position.y)<.6 and door.opening_center().distance_to(player.position+Vector3.UP)<2 and not door.is_open:
                    door.ai_open(player.position)
        else:
            Input.action_release("move_forward")
        player._physics_process(1.0/60)
        walked += buddy.position.distance_to(previous)
        previous = buddy.position
        if player_arrived and gap<3.6 and absf(buddy.position.y-target.y)<.5:
            arrived=true
            break
    Input.action_release("move_forward")
    return {"ok":arrived,"frames":frames,"buddy_walked_m":walked,"peak_separation_m":peak,"player_end":player.position,"buddy_end":buddy.position,"target":target,"order":buddy.order}
