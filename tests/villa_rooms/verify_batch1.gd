extends Node
const Room = preload("res://scripts/world/villa_rooms/batch1_builder.gd")
class DrivenBuddy extends Buddy:
    # Overrides destination choice only, NOT physics, capsule, avoidance or motor.
    func _tick_behavior(delta: float) -> void:
        _move_nav(FOLLOW_SPEED, delta)
var room: Node3D
var world: Node3D
var passed := 0
var failed := 0
var route_results: Array = []
func _ready() -> void:
    call_deferred("run")
func check(value: bool, label: String) -> void:
    if value: passed += 1
    else: failed += 1
    print("PASS " if value else "FAIL ", label)
func run() -> void:
    world = Node3D.new()
    add_child(world)
    room = Room.new()
    world.add_child(room)
    for i in 300:
        if room.ready_for_actors:break
        await get_tree().physics_frame
    check(room.ready_for_actors,"room baked actual static colliders")
    check(room.lights.size() == 3,"three owned practical lights")
    check(room.region.find_children("*","CollisionShape3D",true,false).all(func(c): return c.shape is BoxShape3D),"no trimesh furniture collisions")
    check(room.models.get_child_count() == 10,"all ten furnished room modules loaded")
    room.set_quality("Low")
    check(not room.environment.ssao_enabled and not room.environment.glow_enabled,"local Low postprocessing")
    check(room.lights.all(func(l): return l.shadow_enabled),"local Low preserves room shadow flags")
    room.set_quality("Balanced")
    if "--low" in OS.get_cmdline_user_args():room.set_quality("Low")
    var p := Player.new()
    p.position = Vector3(5.2,3.43,-3.9)
    world.add_child(p)
    p.set_physics_process(false)
    var b := DrivenBuddy.new()
    b.position = Vector3(4.6,3.43,-3.7)
    world.add_child(b)
    b._player = p
    b._nav.set_navigation_map(room.navigation_map)
    b.set_physics_process(false)
    var cap := (p.get_child(0) as CollisionShape3D).shape as CapsuleShape3D
    check(is_equal_approx(cap.radius,0.34) and is_equal_approx(cap.height,1.8),"production Player capsule unchanged")
    check(is_equal_approx(b._nav.radius,0.34) and is_equal_approx(b._nav.target_desired_distance,1.0),"production Buddy navigation defaults unchanged")
    # Physical blocking control: a closed production door must block real Player.
    p.set_physics_process(true)
    p._yaw = 0.0
    Input.action_press("move_forward")
    for i in 100:await get_tree().physics_frame
    Input.action_release("move_forward")
    p.set_physics_process(false)
    check(p.position.z > -4.75,"closed real door blocks production Player")
    check(p._door_aimed() == room.door,"production Player interaction ray hits new door")
    var interact:=InputEventAction.new()
    interact.action="interact"
    interact.pressed=true
    p._unhandled_input(interact)
    interact.pressed=false
    p._unhandled_input(interact)
    for i in 35:await get_tree().physics_frame
    check(room.door.open_frac>0.15 and room.door.open_frac<0.5,"production interact tap cracks imported door")
    var flash:=InputEventAction.new()
    flash.action="flashlight"
    flash.pressed=true
    var initial:=p.flashlight_on
    p._unhandled_input(flash)
    check(p.flashlight_on != initial and p.flashlight.visible==p.flashlight_on,"production flashlight action toggles real light")
    room.door.swing_open(Vector3(5.2,3.4,-3.8))
    for i in 40:await get_tree().physics_frame
    check(room.door.open_frac > 0.99,"production door swing completes with imported leaf")
    for route in room.spec.routes:
        for reverse in [false,true]:
            var start: String = route[1] if reverse else route[0]
            var finish: String = route[0] if reverse else route[1]
            var a := Room.vec(room.spec.anchors[start])
            var z := Room.vec(room.spec.anchors[finish])
            b.position = Vector3(4.6,3.43,-3.7)
            var pr: Dictionary = await walk_player(p,a,z)
            check(pr.ok,"Player actual " + start + " -> " + finish)
            p.position = Vector3(4.6,3.43,-3.7)
            var br: Dictionary = await walk_buddy(b,a,z)
            check(br.ok,"Buddy actual " + start + " -> " + finish)
            route_results.append({"from":start,"to":finish,"player":pr,"buddy":br})
    b.queue_free()
    p.queue_free()
    room.door.close_door()
    for i in 65:await get_tree().physics_frame
    check(room.door.open_frac < 0.01,"production door closes")
    var quality: String = room.quality
    world.queue_free()
    await get_tree().process_frame
    # QA lifecycle only: stop existing production audio through its public API.
    # Audio mixing is wall-clock threaded: fixed-FPS frames alone do not drain it.
    # Do not clear the bank, swap production scripts or suppress leak diagnostics.
    var stopped: int = AudioManager.stop_all()
    var drain_started: int = Time.get_ticks_usec()
    while Time.get_ticks_usec() - drain_started < 250000:
        await get_tree().process_frame
        OS.delay_msec(2)
    var drain_elapsed: float = (Time.get_ticks_usec() - drain_started) / 1000000.0
    for i in 2:await get_tree().process_frame
    check(get_tree().get_nodes_in_group("sfx_players").is_empty(),"QA shutdown frees transient audio players")
    var report := {"scope":"isolated fixture: actual Player input and Buddy production motor/physics with directed destination; not full squad command tree", "quality":quality,"passed":passed,"failed":failed,"routes":route_results,"teardown":{"audio_stop_api":"AudioManager.stop_all", "wall_clock_wait_seconds":drain_elapsed,"stopped_players":stopped,"remaining_transient_nodes":get_tree().get_nodes_in_group("sfx_players").size()}}
    FileAccess.open("user://bedroom-verify.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
    print("ROOM_VERIFY ",JSON.stringify(report))
    get_tree().quit(0 if failed == 0 else 1)
func planar(a: Vector3,b: Vector3) -> float:
    return Vector2(a.x,a.z).distance_to(Vector2(b.x,b.z))
func walk_player(p: Player,a: Vector3,z: Vector3) -> Dictionary:
    p.position=a+Vector3.UP*0.03
    p.velocity=Vector3.ZERO
    for i in 4:await get_tree().physics_frame
    var path := NavigationServer3D.map_get_path(room.navigation_map,a,z,true)
    if path.size()<2:return {"ok":false,"reason":"no nav route"}
    p.set_physics_process(true)
    var max_step:=0.0
    var steps:=0
    var prev:=p.position
    for target in path:
        while planar(p.position,target)>0.16 and steps<900:
            var d: Vector3=target-p.position
            p._yaw=atan2(-d.x,-d.z)
            Input.action_press("move_forward")
            await get_tree().physics_frame
            max_step=maxf(max_step,p.position.distance_to(prev))
            prev=p.position
            steps+=1
    Input.action_release("move_forward")
    p.set_physics_process(false)
    var error:=planar(p.position,z)
    return {"ok":error<0.22 and absf(p.position.y-3.4)<0.1 and max_step<0.18,"end":str(p.position),"goal_error":error,"max_step":max_step,"physics_frames":steps,"path_points":path.size()}
func walk_buddy(b: Buddy,a: Vector3,z: Vector3) -> Dictionary:
    b.position=a+Vector3.UP*0.03
    b.velocity=Vector3.ZERO
    b._nav.target_position=z
    for i in 4:await get_tree().physics_frame
    var previous:=b.position
    var max_step:=0.0
    var steps:=0
    var before:=Buddy.unstuck_runs
    b.set_physics_process(true)
    while (planar(b.position,z)>1.02 or absf(b.position.y-3.4)>0.1) and steps<900:
        await get_tree().physics_frame
        max_step=maxf(max_step,b.position.distance_to(previous))
        previous=b.position
        steps+=1
    b.set_physics_process(false)
    # Door route requires the entire real capsule to reach the other side.
    var crossed:=true
    if a.z > -5 and z.z < -5: crossed=b.position.z+0.34 < -5.11
    if a.z < -5 and z.z > -5: crossed=b.position.z-0.34 > -4.89
    return {"ok":planar(b.position,z)<=1.02 and crossed and max_step<0.18 and Buddy.unstuck_runs==before,"end":str(b.position),"goal_error":planar(b.position,z),"max_step":max_step,"physics_frames":steps,"recovery_events":Buddy.unstuck_runs-before,"whole_capsule_crossed":crossed}
