extends Node
## Automated operator: real Player movement, production weapon/ammo, active AI,
## real F/V interactions. No positions/health/counters/events are rewritten.
## Not human skill/feel certification. Explicit seed and isolated profile.
const B=preload("res://scripts/world/villa_mission_builder.gd")
var controller:=false
var checks:=0
var failures:=0
var result: Dictionary={}
var scene: Node3D
var actor: Player
var frames:=0
var max_step:=0.0
var previous:=Vector3.ZERO
var visited: Dictionary={}
var door_actions:=0
func _ready() -> void:
    if not controller:
        var driver: Node=get_script().new();driver.controller=true
        get_tree().root.add_child.call_deferred(driver);return
    process_mode=Node.PROCESS_MODE_ALWAYS
    EventBus.run_finished.connect(func(value: Dictionary):result=value)
    _run.call_deferred()
func check(v: bool,message: String) -> void:
    checks+=1
    if not v:failures+=1
    print("[PLAY-OK] " if v else "[PLAY-FAIL] ",message)
func wait_scene() -> bool:
    var deadline:=Time.get_ticks_msec()+45000
    while Time.get_ticks_msec()<deadline:
        var n:=get_tree().current_scene
        if n!=null and n.get("level_ready")==true and n.get("player")!=null:
            scene=n;actor=n.player;return true
        await get_tree().physics_frame
    return false
func look(at: Vector3) -> void:
    var d:=at-actor.eye_position()
    actor._yaw=atan2(-d.x,-d.z)-actor._recoil_yaw
    actor._pitch=atan2(d.y,Vector2(d.x,d.z).length())-actor._recoil_pitch
func event(action: String) -> void:
    var e:=InputEventAction.new();e.action=action;e.pressed=true
    actor._unhandled_input(e)
func stop() -> void:
    Input.action_release("move_forward");Input.action_release("fire")
func tick() -> void:
    await get_tree().physics_frame
    frames+=1
    var step:=actor.global_position-previous
    max_step=maxf(max_step,Vector2(step.x,step.z).length())
    previous=actor.global_position
    visited[preload("res://scripts/world/floors.gd").floor_of(0,actor.global_position.y)]=true
func visible_enemy() -> Enemy:
    var best: Enemy=null;var near:=20.0
    for node in get_tree().get_nodes_in_group("enemies"):
        var enemy:=node as Enemy
        if not enemy.can_be_engaged():continue
        var d:=actor.global_position.distance_to(enemy.global_position)
        if d>near:continue
        var q:=PhysicsRayQueryParameters3D.create(actor.eye_position(),enemy.global_position+Vector3.UP*1.2,1|4|8|64)
        q.exclude=[actor.get_rid()]
        var hit:=scene.get_world_3d().direct_space_state.intersect_ray(q)
        if not hit.is_empty() and hit.collider==enemy:best=enemy;near=d
    return best
func combat() -> bool:
    var enemy:=visible_enemy()
    if enemy==null:Input.action_release("fire");return false
    Input.action_release("move_forward")
    look(enemy.global_position+Vector3.UP*1.2)
    Input.action_press("aim")
    var weapon:=actor.weapon_mgr.current()
    if weapon.ammo_in_mag==0:weapon.start_reload()
    Input.action_press("fire")
    await tick()
    return true
func clear_door() -> bool:
    var best: Door=null;var near:=2.0
    for node in get_tree().get_nodes_in_group("doors"):
        var d:=node as Door
        var v:=d.opening_center()-actor.global_position-Vector3.UP
        if absf(v.y)>.5:continue
        var gap:=Vector2(v.x,v.z).length()
        if gap<near and (not d.is_open or actor.is_on_wall()):best=d;near=gap
    if best==null:return false
    stop();look(best.opening_center())
    await tick()
    event("melee");door_actions+=1
    print("[PLAY-DOOR] ",best.name," angle=",best.open_frac," player=",actor.global_position)
    for frame in 30:
        if actor.is_dead or not result.is_empty():break
        await tick()
    return true
func move_to(goal: Vector3, reach: float=.2, suspect: Enemy=null) -> bool:
    var deadline:=Time.get_ticks_msec()+60000
    var attempts:=0
    while Time.get_ticks_msec()<deadline and frames<72000 and not actor.is_dead and result.is_empty():
        if suspect!=null and (suspect.out_of_fight() or (suspect.state==Enemy.State.SURRENDER and actor.global_position.distance_to(suspect.global_position)<1.8)):stop();return true
        var flat:=Vector2(goal.x-actor.global_position.x,goal.z-actor.global_position.z).length()
        if flat<=reach and absf(goal.y-actor.global_position.y)<.22:stop();return true
        var path:=NavigationServer3D.map_get_path(scene.get_world_3d().navigation_map,actor.global_position,goal,true)
        if path.size()<2:return false
        var index:=1
        var moved_from:=actor.global_position
        var stuck:=0
        while index<path.size() and not actor.is_dead and result.is_empty():
            if suspect!=null and (suspect.out_of_fight() or (suspect.state==Enemy.State.SURRENDER and actor.global_position.distance_to(suspect.global_position)<1.8)):stop();return true
            if await combat():continue
            var delta:=path[index]-actor.global_position
            if Vector2(delta.x,delta.z).length()<.16 and absf(delta.y)<.26:index+=1;continue
            if actor.is_on_wall() and stuck>20:
                if await clear_door():stuck=0;break
            look(actor.eye_position()+Vector3(delta.x,0,delta.z))
            Input.action_release("fire");Input.action_press("move_forward")
            await tick()
            if actor.global_position.distance_to(moved_from)<.06:stuck+=1
            else:moved_from=actor.global_position;stuck=0
            if stuck>180 or frames>=72000:break
        attempts+=1
        if attempts>20:break
    stop()
    for i in actor.get_slide_collision_count():
        var hit:=actor.get_slide_collision(i)
        print("[PLAY-BLOCKER] ",hit.get_collider()," position=",hit.get_position())
    print("[PLAY-MOVE-FAIL] ",actor.global_position," -> ",goal," hp=",actor.hp," frames=",frames)
    return false
func handle_enemies() -> bool:
    for trip in 30:
        if actor.is_dead or not result.is_empty():return false
        var closest: Enemy=null;var length:=INF
        for node in get_tree().get_nodes_in_group("enemies"):
            var e:=node as Enemy
            if e.out_of_fight():continue
            var path:=NavigationServer3D.map_get_path(scene.get_world_3d().navigation_map,actor.global_position,e.global_position,true)
            var n:=0.0
            for i in range(1,path.size()):n+=path[i].distance_to(path[i-1])
            if path.size()>=2 and n<length:closest=e;length=n
        if closest==null:return true
        var target:=closest.global_position
        print("[PLAY-APPROACH] ",closest.name," at=",closest.position," state=",closest.state," hp=",actor.hp)
        if not await move_to(target,.2,closest):return false
        for frame in 360:
            if closest.out_of_fight():break
            if closest.state==Enemy.State.SURRENDER:
                stop();look(closest.global_position+Vector3.UP*.6)
                await tick()
                if actor._cuff_target==null:event("interact")
                Input.action_press("interact")
            else:
                await combat()
            await tick()
        Input.action_release("interact");actor._on_interact_released()
        if not closest.out_of_fight():return false
    return false
func _run() -> void:
    GameState.mission=0;GameState.op=0;GameState.difficulty=0;GameState.with_buddy=true
    GameState.daily_mode=false;GameState.auto_start=true;GameState.pending_seed=20261019
    get_tree().change_scene_to_file("res://scenes/main.tscn")
    if not await wait_scene():check(false,"formal ready timeout");AudioManager.request_quit(1);return
    for cycle in 3:
        result={};frames=0;max_step=0;previous=actor.global_position;visited={};door_actions=0
        check(await handle_enemies(),"active-AI operator handled all enemies cycle "+str(cycle))
        if actor.is_dead or failures>0:break
        for row in B.read().evidence:
            if not await move_to(B.point(scene,row.approach),.2):check(false,"reach evidence "+row.label);break
            var target: Evidence=null
            for node in get_tree().get_nodes_in_group("evidence"):
                if node.label==row.label:target=node
            if target==null:continue
            stop();look(target.global_position)
            for frame in 3:await tick()
            check(actor._evidence_aimed()==target,"physical ray reaches evidence "+row.label)
            event("interact")
            await tick()
        if failures>0:break
        check(scene.gm.evidence_taken==3,"real F interactions collected all evidence")
        check(await move_to(B.point(scene,"service.front"),1.4),"return on foot to extraction")
        stop()
        for frame in 240:
            if not result.is_empty():break
            await tick()
        check(result.get("won",false),"real complete sweep cycle "+str(cycle))
        check(visited.size()==3,"operator physically visited B1/1F/2F")
        check(max_step<.18,"no hidden horizontal teleport")
        print("[PLAY-CYCLE] ",JSON.stringify({"cycle":cycle,"frames":frames,"hp":actor.hp,"shots":scene.gm.shots_fired,"kills":scene.gm.kills,"arrests":scene.gm.arrests,"evidence":scene.gm.evidence_taken,"doors":door_actions,"max_step":max_step,"won":result.get("won",false)}))
        if failures>0:break
        if cycle<2:
            seed(20261019+cycle)
            scene.results.restart_requested.emit()
            if not await wait_scene():check(false,"retry ready timeout");break
    stop();Input.action_release("aim")
    print("[PLAY-FULL-DONE] checks=%d failures=%d"%[checks,failures])
    if get_tree().current_scene!=null:get_tree().current_scene.queue_free()
    for frame in 3:await get_tree().process_frame
    AudioManager.request_quit(0 if failures==0 else 1)
