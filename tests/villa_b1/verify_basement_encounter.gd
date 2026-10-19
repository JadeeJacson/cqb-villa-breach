extends "res://tests/villa_b1/verify_basement_production.gd"
const Encounter = preload("res://scripts/world/villa_basement_encounter.gd")
var campaign_results := 0
var furniture_walks := 0

func _finish() -> void:
    AudioManager.stop_all()
    await get_tree().process_frame
    print("[B1-CQB-SLICE] furniture_walks=%d checks=%d failed=%d" % [furniture_walks,checks,failures])
    get_tree().quit(failures)

func _campaign_result(_result: Dictionary) -> void:
    campaign_results+=1

func _run() -> void:
    var previous_mission := GameState.mission
    var previous_op := GameState.op
    EventBus.run_finished.connect(_campaign_result)
    var session := Encounter.new()
    add_child(session)
    var built: Dictionary = await session.build("inside")
    _ok(built.ok,"actual CQB session builds with all furniture and real actors")
    if not built.ok:
        print(built)
        session.free()
        _finish()
        return
    session.set_process(false)
    session.manager.set_process(false)
    actor=session.actor
    actor.set_process(false)
    actor.set_physics_process(false)
    actor.global_position=Vector3(-30,2,30)
    for enemy in session.enemies:
        enemy.set_process(false)
        enemy.set_physics_process(false)
    for sync in 3:
        await get_tree().physics_frame
    var def: RefCounted = session.sample.definition
    var bad: Dictionary = session.spec.duplicate(true)
    bad.enemies[0].position=[-5.0,0.0,-7.0]
    _ok(Encounter.specification_error(bad,def)=="defender_wrong_room","wrong-floor defender rejected")
    bad=session.spec.duplicate(true)
    bad.enemies[1].id=bad.enemies[0].id
    _ok(Encounter.specification_error(bad,def)=="invalid_defender","duplicate defender rejected")
    bad=session.spec.duplicate(true)
    bad.base_sha256="changed"
    _ok(not Encounter.specification_error(bad,def).is_empty(),"geometry/spec drift rejected")
    for enemy in session.enemies:
        enemy.set_process(false)
        enemy.set_physics_process(false)
        _ok(_standing(enemy.global_position)=="clear","defender fits actual furniture " + enemy.name)
        _ok(enemy.behavior=="hold" and enemy._post_set and enemy.stance=="alert","authored hold/door watch is active " + enemy.name)
        enemy.collision_layer=0  # Traversal below measures furniture, not live combat.
    for ident in def.anchors:
        if String(ident).begins_with("b1."):
            _ok(_standing(Definition.vec3(def.anchors[ident].position))=="clear","structural anchor remains clear with furniture " + ident)
    var sofa: StaticBody3D = session.sample.nav_region.get_node("B1Slice_lounge_sofa_Collision")
    _ok(sofa.get_meta("pen_mat","")=="wood","fabric sofa does not default to impenetrable hard cover")
    _ok(Weapon.can_penetrate(30.0,"wood") and not Weapon.can_penetrate(10.0,"wood"),"furniture metadata uses existing weapon penetration rule")
    var approach := Definition.vec3(session.spec.evidence.approach)
    _ok(_standing(approach)=="clear","ledger approach is not occupied by chair/table/cabinet")
    var space := get_world_3d().direct_space_state
    var pickup := space.intersect_ray(PhysicsRayQueryParameters3D.create(approach+Vector3.UP*Player.EYE_STAND,session.ledger.global_position,1|4|16))
    if pickup.is_empty() or pickup.collider!=session.ledger:
        print("[B1-LEDGER-PICKUP-HIT] ",pickup)
    _ok(not pickup.is_empty() and pickup.collider==session.ledger,"ledger ray reaches real evidence before furniture")
    _ok((approach+Vector3.UP*Player.EYE_STAND).distance_to(session.ledger.global_position)<2.4,"ledger lies within interaction reach")
    for row in session.spec.enemies:
        var portal: Dictionary = def.portals[row.watch]
        var from := Definition.vec3(portal.start)+Vector3.UP*1.5
        var target := Definition.vec3(row.position)+Vector3.UP*1.3
        var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from,target,1|4))
        _ok(not hit.is_empty() and hit.collider==session.sample.doors[row.watch]._body,"closed door occludes defender " + row.id)
        for entry in session.spec.entries:
            var top := Definition.vec3(def.anchors[session.spec.entries[entry]].position)+Vector3.UP*Player.EYE_STAND
            _ok(not space.intersect_ray(PhysicsRayQueryParameters3D.create(top,target,1|4)).is_empty(),"entry is not exposed directly to " + row.id+" from "+entry)
    for ident in session.sample.doors:
        session.sample.doors[ident].swing_open(Definition.vec3(def.portals[ident].start))
    for index in 30:
        await get_tree().physics_frame
    for row in session.spec.enemies:
        var portal: Dictionary = def.portals[row.watch]
        var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Definition.vec3(portal.start)+Vector3.UP*1.5,Definition.vec3(row.position)+Vector3.UP*1.3,1|4))
        _ok(hit.is_empty(),"opened door exposes authored defender without furniture blocking " + row.id)
    # Canonical nav sources must match actual default-open production panels,
    # and must never become extra physical/ballistic obstacles.
    for row in session.sample.b1_spec.doors:
        var source: StaticBody3D = session.sample.nav_region.get_node("B1NavOpenLeaf_"+String(row.portal).replace(".","_"))
        var proxy: CollisionShape3D = source.get_child(0)
        var actual: CollisionShape3D = session.sample.doors[row.portal]._body.get_child(0)
        _ok(source.collision_layer==128 and source.collision_mask==0,"nav-only leaf has isolated mask "+row.portal)
        _ok(proxy.global_transform.is_equal_approx(actual.global_transform),"nav-only source matches real default-open panel pose "+row.portal)
        _ok(proxy.shape.size.is_equal_approx(actual.shape.size),"nav-only source matches real panel size "+row.portal)
    # Real production perception and ballistic calls, with fixed actor setup.
    # Actors are held stationary here: not a complete real-time firefight test.
    for index in session.enemies.size():
        var enemy: Enemy = session.enemies[index]
        var row: Dictionary = session.spec.enemies[index]
        actor.global_position=Definition.vec3(def.portals[row.watch].start)
        for sync in 2:
            await get_tree().physics_frame
        enemy._update_vision()
        _ok(enemy._has_los and enemy.state==Enemy.State.COMBAT,"production vision acquires player through open doorway " + row.id)
        actor.hp=100.0
        seed(int(session.spec.seed)+index)
        for shot in 3:
            enemy._fire_one_shot()
        _ok(actor.hp<100.0 and actor.hp>0.0,"production ballistic ray can damage exposed player " + row.id)
    actor.hp=100.0
    actor.global_position=Vector3(-30,2,30)
    # Sweep physical leaf volumes through BOTH directions and intermediate angles.
    # Existing walls are not furniture: report only base and slice fixture bodies.
    for row in session.sample.b1_spec.doors:
        var door: Door = session.sample.doors[row.portal]
        var original_angle := door._a
        var original_dir := door._dir
        var shape: CollisionShape3D = door._body.get_child(0)
        for direction in [-1.0,1.0]:
            for angle in range(0,101,5):
                door.restore_to(door.global_position,deg_to_rad(angle),direction)
                var query := PhysicsShapeQueryParameters3D.new()
                query.shape=shape.shape
                query.transform=shape.global_transform
                query.collision_mask=1
                var fixtures: Array[String] = []
                for hit in space.intersect_shape(query,64):
                    var name := String(hit.collider.name)
                    if name.begins_with("B1Slice_") or name.begins_with("B1Blockout_"):
                        fixtures.append(name)
                _ok(fixtures.is_empty(),"door sweep clears furniture " + row.portal+" "+str(direction)+" "+str(angle))
                if not fixtures.is_empty():
                    print("[B1-FURNITURE-SWEEP-HIT] ",row.portal," ",direction," ",angle," ",fixtures)
        door.restore_to(door.global_position,original_angle,original_dir)
    var map: RID = get_world_3d().navigation_map
    # All B1 structural routes, both directions, now with the five extra furniture
    # colliders included in the bake. No runtime enemies during these walks.
    var routes: Array = session.sample.b1_spec.routes.duplicate(true)
    for entry in session.spec.entries:
        routes.append({"id":"slice."+entry+"_ledger","from":session.spec.entries[entry],"to":"slice.ledger","via":["b1.a.arrival" if entry=="inside" else "b1.a.outside_bottom"]})
    for route in routes:
        for reverse in [false,true]:
            var origin := Definition.vec3(def.anchors[route.from].position)
            var goal := approach if route.to=="slice.ledger" else Definition.vec3(def.anchors[route.to].position)
            var stops: Array[Vector3] = [origin]
            for ident in route.get("via",[]):
                stops.append(Definition.vec3(def.anchors[ident].position))
            stops.append(goal)
            if reverse:
                stops.reverse()
                var swap := origin
                origin=goal
                goal=swap
            var path := PackedVector3Array()
            var valid := true
            for index in range(1,stops.size()):
                var segment := NavigationServer3D.map_get_path(map,stops[index-1],stops[index],true)
                valid=valid and segment.size()>=2 and segment[segment.size()-1].distance_to(stops[index])<.3
                path.append_array(segment)
            var ident: String = route.id+(".reverse" if reverse else ".forward")
            _ok(valid,"furnished navigation reaches all stops " + ident)
            if not valid:
                continue
            var physical := _physical_waypoints(path)
            _ok(physical.ok,"furnished navigation has physical support " + ident)
            if not physical.ok:
                continue
            walk_frame_limit=maxi(900,int(_length(path)/.055*1.5))
            var report: Dictionary = await _walk(physical.path,origin,goal)
            furniture_walks+=1
            _ok(report.passed and report.max_horizontal_step<=.18,"real Player traverses furniture layout " + ident)
            print("[B1-FURNITURE-WALK] ",ident," ",report)
    _ok(furniture_walks==30,"13 B1 routes + 2 entry/ledger routes, both ways")
    # Actual production surrender/arrest/evidence signals, not fake counter writes.
    var exit := Definition.vec3(def.anchors[session.spec.exits[0]].position)
    _ok(not session.objective_complete(exit),"exit alone cannot win")
    session.enemies[0]._surrender()
    _ok(session.manager.surrenders==1 and session.manager._handled.is_empty(),"surrender without cuffs is not handled")
    for enemy in session.enemies:
        if enemy.state!=Enemy.State.SURRENDER:
            enemy._surrender()
        enemy.arrest()
        enemy.arrest()
    _ok(session.manager._handled.size()==3 and session.manager.arrests==3,"production arrest events count three suspects once")
    _ok(not session.objective_complete(exit),"all suspects without ledger cannot win")
    actor.global_position=approach
    actor.cam.look_at(session.ledger.global_position,Vector3.UP)
    for sync in 2:
        await get_tree().physics_frame
    _ok(actor._evidence_aimed()==session.ledger,"real Player aim selects ledger around chair/table")
    actor._on_interact_pressed()
    _ok(session.manager.evidence_taken==1,"actual Evidence.take signal reaches GameManager")
    _ok(not session.objective_complete(approach),"ledger and suspects still require exfil")
    _ok(not session.at_exit(exit+Vector3.DOWN*3.2),"same XZ on B1 does not count as upper exit")
    _ok(session.objective_complete(exit),"all objectives plus actual upper exit complete")
    actor.global_position=exit  # Objective wiring fixture only; traversal tested above.
    session._process(0.0)
    _ok(session.finished and session.won and not session.manager.is_running,"local victory stops session without campaign finish")
    _ok(campaign_results==0,"slice emits no campaign result or rank-write path")
    session.free()
    actor=null
    await get_tree().process_frame
    _ok(GameState.mission==previous_mission and GameState.op==previous_op,"mission/op restored on slice exit")
    # The other entry must actually build; also exercise real death signal isolation.
    session=Encounter.new()
    add_child(session)
    built=await session.build("outside")
    _ok(built.ok,"outside entry actually builds")
    if built.ok:
        for enemy in session.enemies:
            enemy.set_physics_process(false)
        var expected := Definition.vec3(session.sample.definition.anchors[session.spec.entries.outside].position)
        _ok(session.actor.global_position.distance_to(expected)<.08,"outside entry spawns at exterior stair landing")
        EventBus.player_died.emit()
        _ok(session.finished and not session.won,"production player death event fails local slice")
        _ok(campaign_results==0,"failure also avoids campaign result/save path")
    session.free()
    await get_tree().process_frame
    _finish()
