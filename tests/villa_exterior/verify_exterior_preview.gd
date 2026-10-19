extends Node3D
var checks:=0
var failures:=0
func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:failures+=1
    print("  OK   " if ok else "[FAIL] ",label)
func _ready() -> void:_run.call_deferred()
func _run() -> void:
    var scene=load("res://scenes/dev/villa_exterior_m1.tscn").instantiate()
    add_child(scene)
    var deadline:=Time.get_ticks_msec()+30000
    while not scene.ready_for_input and Time.get_ticks_msec()<deadline:await get_tree().process_frame
    check(scene.ready_for_input,"actual F6 preview builds navigation and production Player")
    if scene.ready_for_input:
        check(scene.actor is Player,"preview uses real Player not camera proxy")
        check(scene.actor.global_position.distance_to(Vector3(-5,.03,-4.5))<.2,"initial courtyard spawn")
        for row in [[KEY_F1,"m1.courtyard"],[KEY_F2,"m1.west_yard"],[KEY_F3,"service.rear"],[KEY_F4,"service.front"],[KEY_F5,"m1.terrace"]]:
            var event:=InputEventKey.new()
            event.keycode=row[0]
            event.pressed=true
            Input.parse_input_event(event)
            for frame in 3:await get_tree().process_frame
            event=InputEventKey.new()
            event.keycode=row[0]
            event.pressed=false
            Input.parse_input_event(event)
            var position:=Vector3(scene.sample.definition.anchors[row[1]].position[0],scene.sample.definition.anchors[row[1]].position[1],scene.sample.definition.anchors[row[1]].position[2])
            check(scene.actor.global_position.distance_to(position)<.2,"dev inspection key works: "+row[1])
        for expected in [false,true]:
            var event:=InputEventKey.new()
            event.keycode=KEY_F6
            event.pressed=true
            Input.parse_input_event(event)
            for frame in 2:await get_tree().process_frame
            event.pressed=false
            Input.parse_input_event(event)
            var matches:=true
            for light in scene.sample.exterior_lights:matches=matches and light.visible==expected
            check(matches,"F6 toggles all separate exterior spotlights: "+str(expected))
        var low:=InputEventKey.new()
        low.keycode=KEY_F7
        low.pressed=true
        Input.parse_input_event(low)
        for frame in 2:await get_tree().process_frame
        var shadows:=true
        for light in scene.sample.exterior_lights:shadows=shadows and light.shadow_enabled
        check(scene.low and shadows,"Low mode preserves exterior occlusion")
    scene.free()
    AudioManager.stop_all()
    await get_tree().process_frame
    print("[EXTERIOR-PREVIEW] checks=%d failed=%d" % [checks,failures])
    get_tree().quit(failures)
