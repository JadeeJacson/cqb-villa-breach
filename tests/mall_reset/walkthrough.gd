extends Node
## Continuous production Player traversal, not a simulated victory or a combat balance test.
## The scene has no hostiles; production doors are opened before route walking.
const Runtime = preload("res://scripts/world/mall_reset/mall_reset_runtime.gd")
var passed := 0
var failed := 0
var runtime: Node3D
var walked := 0.0
func check(ok: bool,label: String) -> void:
    if ok:passed+=1;print("PASS ",label)
    else:failed+=1;push_error("FAIL "+label)
func _ready() -> void:
    var squad := "--buddy" in OS.get_cmdline_user_args()
    var book_first := "--book-first" in OS.get_cmdline_user_args()
    GameState.with_buddy = squad
    runtime = Runtime.new()
    runtime.spawn_hostiles = false
    runtime.with_buddy = squad
    add_child(runtime)
    await runtime.built
    check(runtime.nav_ready,"final dressed world builds")
    if not runtime.nav_ready:AudioManager.request_quit(1);return
    check(is_instance_valid(runtime.buddy)==squad,"selected squad size")
    check(not runtime.can_extract(runtime.exit_point),"empty hands at the exit do not finish")
    for door: Door in runtime.doors.values():door.swing_open()
    for i in 120:await get_tree().physics_frame
    var finishes := 0
    for detail in runtime.world.get_children():
        if not detail.get_meta("mall_finish",false):continue
        finishes += 1
        check(detail.find_children("*","CollisionObject3D",true,false).is_empty(),"visual finish adds no hidden blocker "+detail.name)
    check(finishes==runtime.level.rooms.size(),"every exported room has an audited finish layer")
    runtime._process(0.0)
    check(runtime.ammo_hud.text.begins_with(str(runtime.player.weapon_mgr.current().ammo_in_mag)),"HUD uses actual weapon magazine count")
    check(runtime.hud.get_parent().layer>5 and runtime.hud.get_parent().layer<runtime.interface.layer,"HUD renders above weapon texture and below modal panels")
    var ammo_rect: Rect2 = runtime.ammo_hud.get_global_rect()
    check(ammo_rect.position.x>=0 and ammo_rect.end.x<=1280 and ammo_rect.position.y>=0 and ammo_rect.end.y<=720,"ammo HUD fits 1280x720 viewport")
    var plan: Control = runtime.interface.floorplan
    check(not plan.objectives()[0].done and not plan.objectives()[1].done,"evidence markers initially outstanding")
    check(not plan.objectives()[2].done,"exit marker initially locked")
    var sequence := [1,0] if book_first else [0,1]
    for step in 2:
        var index: int = sequence[step]
        var id: String = "mall.a.office" if index==0 else "mall.a.evidence"
        var goal: Vector3 = runtime.anchor(id)+Vector3(0,0,1.1)
        var reached := await walk_to(goal)
        check(reached,"continuous Player movement reaches "+id)
        if not reached:break
        var evidence: Evidence = runtime.evidence[index]
        var direction: Vector3 = (evidence.global_position-runtime.player.cam.global_position).normalized()
        runtime.player._yaw = atan2(-direction.x,-direction.z)
        runtime.player._pitch = asin(direction.y)
        for i in 6:await get_tree().physics_frame
        check(runtime.player._evidence_aimed()==evidence,"actual first-person ray targets "+id)
        runtime.player._on_interact_pressed()
        for i in 3:await get_tree().physics_frame
        check(runtime.collected==step+1,"actual Player F interaction collects "+id)
        check(plan.objectives()[index].done,"floorplan marks collected objective "+id)
    if runtime.collected==2:
        check(plan.objectives()[2].done,"real evidence collection unlocks exit marker")
        check(not runtime.can_extract(runtime.player.position),"must physically return to plaza")
        check("1F" in runtime.hud.text,"guide directs player to the exit floor")
        var reached := await walk_to(runtime.anchor("mall.a.exit"))
        check(reached,"continuous Player movement returns to south plaza")
        for i in 5:await get_tree().physics_frame
        check(runtime.mission_won and runtime.interface.result_panel.visible,"actual exit proximity completes mission and displays debrief")
    else:check(false,"walkthrough collected both objectives")
    check(walked>150.0,"player physically travelled more than 150m without teleporting")
    print("MALL_WALKTHROUGH distance_m=",walked)
    print("MALL_WALKTHROUGH passed=%d failed=%d" % [passed,failed])
    AudioManager.request_quit(0 if failed==0 else 1)
func walk_to(goal: Vector3) -> bool:
    var report: Dictionary = runtime.route_report(runtime.player.global_position,goal)
    if not report.ok:return false
    var map: RID = runtime.nav.get_navigation_map()
    var path := NavigationServer3D.map_get_path(map,NavigationServer3D.map_get_closest_point(map,runtime.player.global_position),NavigationServer3D.map_get_closest_point(map,goal),true)
    var index := 1
    var last: Vector3 = runtime.player.global_position
    Input.action_press("move_forward")
    for frame in 18000:
        if runtime.mission_won:
            Input.action_release("move_forward")
            return true
        var current: Vector3 = runtime.player.global_position
        walked += current.distance_to(last)
        last = current
        if Vector2(current.x-goal.x,current.z-goal.z).length()<.35 and absf(current.y-goal.y)<.3:
            Input.action_release("move_forward")
            return true
        while index<path.size()-1 and Vector2(current.x-path[index].x,current.z-path[index].z).length()<.38 and absf(current.y-path[index].y)<.45:index+=1
        var aim: Vector3 = path[index] if index<path.size() else goal
        var direction := aim-current
        runtime.player._yaw = atan2(-direction.x,-direction.z)
        runtime.player._pitch = 0.0
        if frame>0 and frame%600==0:
            for collision in runtime.player.get_slide_collision_count():
                var hit: KinematicCollision3D = runtime.player.get_slide_collision(collision)
                print("WALK_COLLISION ",hit.get_collider().get_path()," at=",hit.get_position()," normal=",hit.get_normal())
        if frame%600==0:print("WALK frame=",frame," at=",current," target=",aim," point=",index,"/",path.size())
        await get_tree().physics_frame
    Input.action_release("move_forward")
    print("WALK_FAILED at=",runtime.player.global_position," goal=",goal)
    return false
