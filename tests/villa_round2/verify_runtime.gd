extends Node3D
const Runtime=preload("res://scripts/dev/villa_round2_runtime.gd")
var checks:=0
var failures:=0
func check(value: bool, message: String) -> void:
    checks+=1
    if not value:
        failures+=1
        printerr("[VILLA-R2-FAIL] ",message)
func _ready() -> void:
    _run.call_deferred()
func _run() -> void:
    var mission_before:=GameState.mission
    var op_before:=GameState.op
    var invalid:=Runtime.new()
    invalid.auto_build=false
    add_child(invalid)
    var rejected: Dictionary=await invalid.build("unknown")
    check(not rejected.ok and rejected.error=="unknown_slice_entry","invalid entry rejected")
    check(invalid.get_child_count()==0,"invalid entry creates no world or actors")
    invalid.free()
    var blocker:=StaticBody3D.new()
    blocker.collision_layer=1
    blocker.position=Vector3(-2.8,.9,-7)
    var collision:=CollisionShape3D.new()
    var block_shape:=BoxShape3D.new()
    block_shape.size=Vector3(.6,1.8,.6)
    collision.shape=block_shape
    blocker.add_child(collision)
    add_child(blocker)
    for frame in 2:await get_tree().physics_frame
    var occupied:=Runtime.new()
    occupied.auto_build=false
    add_child(occupied)
    var denied: Dictionary=await occupied.build()
    check(not denied.ok and denied.error=="occupied_runtime_spawn: player","real occupied entry rejected")
    check(occupied.enemies.is_empty() and occupied.actor==null,"occupied entry spawns no actors")
    occupied.free()
    blocker.free()
    for frame in 3:await get_tree().physics_frame
    check(GameState.mission==mission_before and GameState.op==op_before,"failed build preserves mission")
    for cycle in 3:
        var runtime:=Runtime.new()
        runtime.auto_build=false
        add_child(runtime)
        var result: Dictionary=await runtime.build()
        check(result.get("ok",false),"build cycle "+str(cycle)+": "+str(result))
        if not result.get("ok",false):
            runtime.free()
            break
        check(runtime.sample.definition.rooms.size()==37,"37 current rooms")
        check(runtime.sample.doors.size()==30,"30 current doors")
        check(runtime.enemies.size()==3,"three existing objective defenders")
        check(not runtime.objective_complete(runtime.actor.global_position),"entry cannot auto-win")
        for frame in 120:await get_tree().physics_frame
        check(runtime.manager.is_running,"active AI scene still running")
        check(runtime.actor.global_position.y>-.2,"player has not fallen through entry")
        # Real production door animation, not restore_to / direct angle writes.
        for ident in ["b1.p.arrival_wine","m1.gallery_north_bedroom"]:
            check(runtime.sample.doors.has(ident),"required door present: "+ident)
            if not runtime.sample.doors.has(ident):continue
            var door: Door=runtime.sample.doors[ident]
            door.swing_open()
            for frame in 90:await get_tree().physics_frame
            check(not door.is_closed() and door._a>1.0,"animated door opened: "+ident)
            door.close_door()
            for frame in 90:await get_tree().physics_frame
            check(door.is_closed(),"animated door closed: "+ident)
        # Predicate coverage only: these assertions are NOT a full task traversal.
        var exit_at: Vector3=runtime.sample.root.to_global(Runtime.WorldBuilder.D.vec3(runtime.sample.definition.anchors[runtime.spec.exits[0]].position))
        check(not runtime.objective_complete(exit_at),"exit before objectives rejected")
        runtime.manager.evidence_taken=1
        check(not runtime.objective_complete(exit_at),"evidence alone cannot win")
        runtime.manager.evidence_taken=0
        runtime.free()
        for frame in 3:await get_tree().physics_frame
        check(get_tree().get_nodes_in_group("enemies").is_empty(),"no leaked enemies after teardown")
        check(get_tree().get_nodes_in_group("player").is_empty(),"no leaked player after teardown")
        check(GameState.mission==mission_before and GameState.op==op_before,"global mission restored")
        AudioManager.stop_all()
    var ui:=Runtime.new()
    add_child(ui)
    var deadline:=Time.get_ticks_msec()+30000
    while not ui.ready_for_play and Time.get_ticks_msec()<deadline:
        await get_tree().physics_frame
    check(ui.ready_for_play,"actual scene startup completes within budget")
    if ui.ready_for_play:
        for frame in 2:await get_tree().physics_frame
        check(ui.status!=null and ui.controls.get_child_count()==3,"actual task UI and actions constructed")
        var pause:=InputEventAction.new()
        pause.action="ui_cancel"
        pause.pressed=true
        ui._unhandled_input(pause)
        check(get_tree().paused and ui.controls.visible,"pause exposes controls")
        ui._resume()
        check(not get_tree().paused and not ui.controls.visible,"resume restores running state")
    ui.free()
    for frame in 3:await get_tree().physics_frame
    check(GameState.mission==mission_before and GameState.op==op_before,"UI scene teardown restores mission")
    print("[VILLA-R2-DONE] checks=%d failures=%d"%[checks,failures])
    AudioManager.request_quit(0 if failures==0 else 1)
