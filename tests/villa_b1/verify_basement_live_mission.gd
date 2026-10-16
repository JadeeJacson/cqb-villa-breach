extends Node3D
## Continuous automated single-player mission probe, NOT human/manual-play acceptance.
## Actual Player input/motor, active production AI, doors, weapons, evidence and exit.
## Never repositions an actor, changes health/AI, or calls damage/arrest/take/win APIs.
const Encounter = preload("res://scripts/world/villa_basement_encounter.gd")
const Definition = preload("res://scripts/world/level_definition.gd")
var session: Node3D
var actor: Player
var checks := 0
var failures := 0
var movement_frames := 0
var max_step := 0.0
var last_pos := Vector3.ZERO
var actual_shots := 0
var _entry := "inside"
func _ok(value: bool, label: String) -> void:
    checks+=1
    failures+=0 if value else 1
    print("  OK   " if value else "[FAIL] ",label)
func _ready() -> void:
    _run.call_deferred()
func _action(action: String, pressed: bool) -> void:
    if pressed: Input.action_press(action)
    else: Input.action_release(action)
    var event := InputEventAction.new()
    event.action=action
    event.pressed=pressed
    Input.parse_input_event(event)
func _aim(point: Vector3) -> void:
    var d := point-actor.cam.global_position
    actor._yaw=atan2(-d.x,-d.z)
    actor._pitch=atan2(d.y,Vector2(d.x,d.z).length())
func _frame() -> void:
    await get_tree().physics_frame
    movement_frames+=1
    var step := actor.global_position-last_pos
    max_step=maxf(max_step,Vector2(step.x,step.z).length())
    last_pos=actor.global_position
func _sighted() -> Enemy:
    for enemy in session.enemies:
        if not enemy.can_be_engaged(): continue
        var target: Vector3 = enemy.global_position+Vector3.UP*1.3
        var q := PhysicsRayQueryParameters3D.create(actor.cam.global_position,target,1|4|8|64)
        q.exclude=[actor.get_rid()]
        var hit := get_world_3d().direct_space_state.intersect_ray(q)
        if not hit.is_empty() and (hit.collider==enemy or (hit.collider is Node and enemy.is_ancestor_of(hit.collider))):
            return enemy
    return null
func _combat() -> bool:
    var enemy := _sighted()
    if enemy==null: return true
    _action("move_forward",false)
    _action("aim",true)
    var frames := 0
    var before := actor.weapon_mgr.current().ammo_in_mag
    while frames<360 and not actor.is_dead and enemy.can_be_engaged():
        _aim(enemy.global_position+Vector3.UP*1.45)
        _action("fire",true)
        await _frame()
        frames+=1
        if actor.weapon_mgr.current().ammo_in_mag==0:
            _action("fire",false)
            _action("reload",true)
            _action("reload",false)
    _action("fire",false)
    _action("aim",false)
    actual_shots+=maxi(0,before-actor.weapon_mgr.current().ammo_in_mag)
    print("[LIVE-CONTACT] ",enemy.name," state=",enemy.state," hp=",enemy.hp," player_hp=",actor.hp," frames=",frames)
    return not actor.is_dead and not enemy.can_be_engaged()
func _walk_to(goal: Vector3, label: String, reach: float=.20, stop_on_objective: bool=false) -> bool:
    var path := NavigationServer3D.map_get_path(get_world_3d().navigation_map,actor.global_position,goal,true)
    if path.size()<2:
        _ok(false,"navigation path exists: "+label)
        return false
    # Same existing physical support contract: project only Y, never actor XZ/position.
    for i in path.size():
        var q := PhysicsRayQueryParameters3D.create(path[i]+Vector3.UP*.20,path[i]-Vector3.UP*.40,1)
        var hit := get_world_3d().direct_space_state.intersect_ray(q)
        if hit.is_empty() or hit.normal.y<.7:
            _ok(false,"path has physical support: "+label)
            return false
        path[i].y=hit.position.y
    var next := 0
    var frames := 0
    var deadline := Time.get_ticks_msec()+30000
    while next<path.size() and frames<1800 and Time.get_ticks_msec()<deadline and not actor.is_dead:
        if stop_on_objective and session.finished: break
        if _sighted()!=null and not await _combat(): break
        var d := path[next]-actor.global_position
        var margin := reach if next==path.size()-1 else .16
        if Vector2(d.x,d.z).length()<margin and absf(d.y)<.26:
            next+=1
            continue
        _aim(Vector3(path[next].x,actor.cam.global_position.y,path[next].z))
        _action("move_forward",true)
        await _frame()
        frames+=1
    _action("move_forward",false)
    var diff := actor.global_position-goal
    var good := next==path.size() and Vector2(diff.x,diff.z).length()<reach+.03 and absf(diff.y)<.18 and not actor.is_dead
    if stop_on_objective:
        good=session.finished and session.won and session.at_exit(actor.global_position)
    if not good:
        var collisions: Array = []
        for i in actor.get_slide_collision_count():
            var c := actor.get_slide_collision(i)
            collisions.append({"body":c.get_collider().name,"at":c.get_position(),"normal":c.get_normal()})
        var leaves := {}
        for ident in session.sample.doors:
            var door: Door = session.sample.doors[ident]
            if ident.begins_with("b1."):
                leaves[ident]={"angle":door._a,"dir":door._dir,"body_pos":door._body.global_position,"yaw":door.global_rotation.y}
        print("[LIVE-BLOCKED] ",JSON.stringify({"route":label,"goal":goal,"collisions":collisions,"doors":leaves}))
    _ok(good,"continuous active-AI Player arrives: "+label)
    print("[LIVE-WALK] ",label," at=",actor.global_position," hp=",actor.hp," points=",next,"/",path.size())
    return good
func _portal(ident: String, forward: bool=true) -> bool:
    var portal: Dictionary = session.sample.definition.portals[ident]
    var door: Door = session.sample.doors[ident]
    if door.is_busy:
        for settle in 90:
            if not door.is_busy: break
            await _frame()
    if door.open_frac<.99:
        var latch: Vector3 = door.latch_world()
        var delta: Vector3 = actor.global_position-latch
        delta.y=0
        if actor.cam.global_position.distance_to(latch)>2.20:
            var staging := latch+delta.normalized()*1.65
            staging.y=actor.global_position.y
            if not await _walk_to(staging,ident+".within_F_reach"): return false
        _action("move_forward",false)
        for settle in 60:
            if Vector2(actor.velocity.x,actor.velocity.z).length()<.02: break
            await _frame()  # Real deceleration, never overwrite velocity or position.
        # AI may begin opening while Player approaches. A moving leaf changes
        # the actual interaction-ray target: wait for its real motion to finish
        # here, not only before walking. Never reset the door or suppress AI.
        for settle in 90:
            if not door.is_busy: break
            if _sighted()!=null:
                if not await _combat(): return false
            await _frame()
        if door.open_frac>=.99:
            return await _cross_portal(portal,forward,ident)
        _aim(door.latch_world())
        for frame in 3: await _frame()
        _ok(actor._door_aimed()==door,"real Player F ray acquires door: "+ident)
        if actor._door_aimed()!=door: return false
        if not door.is_closed():
            # Production F closes a cracked leaf; a second, separate hold opens it.
            # This is an explicit player action sequence, not a Door API reset.
            print("[LIVE-F-CLOSE-CRACK] ",ident," fraction=",door.open_frac)
            _action("interact",true)
            # parse_input_event is buffered: let F reach Player BEFORE combat
            # turns the camera away. Same-frame press/release + _combat was a
            # harness race, not evidence that production close_door failed.
            await get_tree().process_frame
            _action("interact",false)
            for settle in 90:
                if door.is_closed(): break
                if _sighted()!=null:
                    if not await _combat(): break
                await _frame()
            _ok(door.is_closed(),"F closes AI-left cracked leaf before new hold: "+ident)
            if not door.is_closed(): return false
            _aim(door.latch_world())
            for frame in 3: await _frame()
        if not forward:
            _action("move_back",true)  # Real S+F pull keeps leaf on authored canonical side.
        print("[LIVE-F-PRESS] ",ident," fraction=",door.open_frac," mode=",door.mode," distance=",actor.cam.global_position.distance_to(door.latch_world()))
        _action("interact",true)
        for frame in 3: await _frame()
        _action("move_back",false)
        var began := Time.get_ticks_msec()
        while Time.get_ticks_msec()-began<300 and not actor.is_dead:
            if _sighted()!=null:
                if not await _combat(): break
            await _frame()
        _action("interact",false)
        for frame in 25:
            if _sighted()!=null:
                if not await _combat(): break
            await _frame()
        print("[LIVE-F-RESULT] ",ident," fraction=",door.open_frac," mode=",door.mode)
        _ok(door.open_frac>.99,"held F actually opens door: "+ident)
        if door.open_frac<.99 or not await _combat(): return false
    return await _cross_portal(portal,forward,ident)
func _cross_portal(portal: Dictionary, forward: bool, ident: String) -> bool:
    # Portal endpoint samples are for topology, not mandatory real-time stopping
    # places: a different live door can occupy one. Traverse to the authored room
    # anchor at unchanged .20m arrival threshold, continuously through this door.
    var room: String = portal.to if forward else portal.from
    var anchor := "b1.a."+room.trim_prefix("b1.")
    if room=="b1.lightwell": anchor="b1.a.outside_bottom"
    return await _walk_to(Definition.vec3(session.sample.definition.anchors[anchor].position),ident+".cross_to_"+room)
func _secure() -> bool:
    for enemy in session.enemies:
        if enemy.state!=Enemy.State.SURRENDER: continue
        var direction: Vector3 = actor.global_position-enemy.global_position
        direction.y=0
        var stop: Vector3 = enemy.global_position+direction.normalized()*1.15
        if not await _walk_to(stop,"cuff approach "+enemy.name,.28): return false
        _aim(enemy.global_position+Vector3.UP*1.1)
        for frame in 3: await _frame()
        _action("interact",true)
        for frame in 65:
            _aim(enemy.global_position+Vector3.UP*1.1)
            await _frame()
        _action("interact",false)
        _ok(enemy.state==Enemy.State.ARRESTED,"real held F cuffs surrendered suspect: "+enemy.name)
        if enemy.state!=Enemy.State.ARRESTED: return false
    return true
func _run() -> void:
    var chosen := OS.get_environment("B1_LIVE_ENTRY")
    if chosen in ["inside","outside"]: _entry=chosen
    session=Encounter.new()
    add_child(session)
    var built: Dictionary = await session.build(_entry)
    _ok(built.ok,"actual authored mission builds: "+_entry)
    if not built.ok:
        _finish()
        return
    actor=session.actor
    if OS.get_environment("B1_LIVE_TRACE")=="1":
        for door in session.sample.doors.values(): door.trace=true
    last_pos=actor.global_position
    _ok(session.enemies.all(func(e):return e.is_physics_processing()),"all three production defenders remain live")
    var start: Vector3 = actor.global_position
    var sequence: Array = []
    if _entry=="inside":
        if not await _walk_to(Definition.vec3(session.sample.definition.anchors["b1.a.arrival"].position),"inside stairs"):
            _finish();return
        sequence=[["b1.p.arrival_wine",true],["b1.p.hall_wine",false],["b1.p.store_hall",false],["b1.p.store_utility",true],["b1.p.store_utility",false],["b1.p.store_hall",true],["b1.p.hall_target",true]]
    else:
        if not await _walk_to(Definition.vec3(session.sample.definition.anchors["b1.a.outside_bottom"].position),"outside stairs"):
            _finish();return
        sequence=[["b1.p.outside_utility",true],["b1.p.store_utility",false],["b1.p.store_hall",true],["b1.p.hall_wine",true],["b1.p.hall_wine",false],["b1.p.hall_target",true]]
    for step in sequence:
        if not await _portal(step[0],step[1]) or not await _secure():
            _finish();return
    if not await _walk_to(Definition.vec3(session.spec.evidence.approach),"ledger approach"):
        _finish();return
    _aim(session.ledger.global_position)
    for frame in 3: await _frame()
    _ok(actor._evidence_aimed()==session.ledger,"real Player acquires evidence prompt")
    _action("interact",true)
    await _frame()
    _action("interact",false)
    _ok(session.manager.evidence_taken==1,"actual F collects ledger")
    _ok(session.manager._handled.size()==3,"all three live suspects handled, not just raised hands")
    if not await _portal("b1.p.hall_target",false) or not await _portal("b1.p.store_hall",false):
        _finish();return
    if _entry=="inside":
        if not await _portal("b1.p.arrival_store",false): _finish();return
    else:
        if not await _portal("b1.p.store_utility",true) or not await _portal("b1.p.outside_utility",false): _finish();return
    if not await _walk_to(start,"return to actual upper landing",.20,true): _finish();return
    for frame in 5: await _frame()
    _ok(session.finished and session.won,"actual task exits through local win path")
    _finish()
func _finish() -> void:
    for action in ["move_forward","move_back","fire","aim","interact"]: _action(action,false)
    _ok(session.finished and session.won,"full live mission must complete, early abort is failure")
    _ok(max_step<=.18,"live physical horizontal step stays within existing .18m bound")
    print("[B1-LIVE-MISSION] entry=%s checks=%d failed=%d frames=%d max_step=%.4f shots=%d hp=%.1f handled=%d evidence=%d won=%s" % [_entry,checks,failures,movement_frames,max_step,actual_shots,actor.hp if is_instance_valid(actor) else -1,session.manager._handled.size() if is_instance_valid(session.manager) else -1,session.manager.evidence_taken if is_instance_valid(session.manager) else -1,session.won])
    session.free()
    AudioManager.stop_all()
    await get_tree().process_frame
    get_tree().quit(failures)
