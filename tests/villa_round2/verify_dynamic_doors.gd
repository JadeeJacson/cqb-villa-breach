extends "res://tests/villa_round2/verify_full_routes.gd"
## Explicit red counterexample: a blind Player motor cannot cross the old
## wrong-side leaf. AI must recover that same physical leaf without warping.
func _run() -> void:
    var sample: Dictionary=Full.create(self)
    var baked: Dictionary=await Full.bake(sample.root)
    _ok(sample.ok and baked.ready,"full furnished dynamic-door fixture")
    var traffic:=preload("res://scripts/world/villa_door_traffic.gd").new()
    sample.root.add_child(traffic)
    for id in sample.doors:
        var d: Door=sample.doors[id]
        d.locked=false
        d.set_meta("ai_open_from",Definition.vec3(sample.definition.portals[id].start))
        d.swing_open() # original wrong-side arrangement, not a test-only collider
    for frame in 60:await get_tree().physics_frame
    actor=Player.new();add_child(actor);actor.set_physics_process(false);actor.set_process(false)
    var buddy:=TrafficMovingBuddy.new();add_child(buddy)
    buddy.set_physics_process(false);buddy._player=actor
    var route: Dictionary={}
    for row in sample.definition.data.routes:
        if row.id=="m1.route.living_hall":route=row
    var origin:=Definition.vec3(sample.definition.anchors[route.from].position)
    var goal:=Definition.vec3(sample.definition.anchors[route.to].position)
    buddy.global_position=Vector3(30,0,30)
    var path:=NavigationServer3D.map_get_path(get_world_3d().navigation_map,origin,goal,true)
    walk_frame_limit=480
    var blind: Dictionary=await _walk(path,origin,goal)
    _ok(not blind.passed,"counterexample stays blocked without interaction")
    actor.global_position=Vector3(30,0,30)
    var ai: Dictionary=await _walk_buddy(buddy,origin,goal)
    print("[DYNAMIC-DOOR] ",JSON.stringify(ai)," recoveries=",traffic.recovery_count)
    _ok(ai.passed,"production Buddy motor crosses corrected dynamic leaf")
    _ok(ai.max_horizontal_step<=.18,"same strict non-warp gate")
    _ok(traffic.recovery_count>0,"normal door close was actually requested")
    var reverse: Dictionary=await _walk_buddy(buddy,goal,origin)
    _ok(reverse.passed and reverse.max_horizontal_step<=.18,"reverse traversal with real collision")
    actor.free();buddy.free();sample.root.free();_finish()
