extends Node
## Headless input smoke test of the actual F6 preview scene; NOT visual review.
var checks := 0
var failures := 0

func _ok(value: bool, label: String) -> void:
    checks+=1
    failures+=0 if value else 1
    print("  OK   " if value else "[FAIL] ",label)

func _ready() -> void:
    _run.call_deferred()

func _key(code: Key) -> void:
    var event := InputEventKey.new()
    event.keycode=code
    event.pressed=true
    Input.parse_input_event(event)
    await get_tree().process_frame
    event=InputEventKey.new()
    event.keycode=code
    event.pressed=false
    Input.parse_input_event(event)
    await get_tree().process_frame

func _run() -> void:
    var packed: PackedScene = load("res://scenes/dev/villa_basement_m1.tscn")
    var preview: Node3D = packed.instantiate()
    add_child(preview)
    var deadline := Time.get_ticks_msec()+45000
    while not preview.ready_for_input and Time.get_ticks_msec()<deadline:
        await get_tree().process_frame
    _ok(preview.ready_for_input,"actual preview builds and navigation becomes ready")
    if preview.ready_for_input:
        _ok(preview.actor is Player,"actual preview owns production Player")
        preview.actor.set_physics_process(false)
        var spawns := {KEY_F1:"b1.a.inside_top",KEY_F2:"b1.a.outside_top",KEY_F4:"b1.a.arrival",KEY_F5:"b1.a.target"}
        for key in spawns:
            await _key(key)
            var expected := Vector3.ZERO
            var position: Array = preview.sample.definition.anchors[spawns[key]].position
            expected=Vector3(position[0],position[1],position[2])+Vector3.UP*.03
            _ok(preview.actor.global_position.distance_to(expected)<.001,"real key teleports to " + spawns[key])
        await _key(KEY_F6)
        _ok(not preview.practicals,"F6 disables practical lights")
        await _key(KEY_F6)
        _ok(preview.practicals,"F6 restores practical lights")
        await _key(KEY_F7)
        _ok(preview.low,"F7 switches to Low")
        await _key(KEY_F7)
        _ok(not preview.low,"F7 restores Balanced")
    preview.free()
    Effects.level_root=null
    AudioManager.stop_all()
    await get_tree().process_frame
    print("[B1-PREVIEW] checks=%d failed=%d" % [checks,failures])
    get_tree().quit(failures)
