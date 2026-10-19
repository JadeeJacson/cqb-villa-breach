extends Node
## Actual standalone preview + viewport input; not main menu/task coverage.
const Preview = preload("res://scenes/dev/villa_rooms/north_bedroom.tscn")
var passed := 0
var failed := 0
func check(ok: bool, label: String) -> void:
    if ok:passed += 1
    else:failed += 1
    print("PASS " if ok else "FAIL ",label)
func key(code: Key) -> void:
    var event := InputEventKey.new()
    event.physical_keycode = code
    event.pressed = true
    get_viewport().push_input(event)
    await get_tree().process_frame
    event = InputEventKey.new()
    event.physical_keycode = code
    event.pressed = false
    get_viewport().push_input(event)
    await get_tree().process_frame
func _ready() -> void:
    call_deferred("run")
func run() -> void:
    var preview := Preview.instantiate()
    add_child(preview)
    for i in 300:
        if preview.buddy != null:break
        await get_tree().physics_frame
    check(preview.buddy is Buddy and preview.player is Player,"preview instantiates real production actors")
    preview.player.set_physics_process(false)
    preview.buddy.set_physics_process(false)
    var room = preview.room
    check(room.ready_for_actors,"preview actual navigation bake ready")
    check(room.quality == "Balanced","preview starts Balanced")
    var events_before: Array = []
    for action in ["interact","flashlight","move_forward"]:
        events_before.append(str(InputMap.action_get_events(action)))
    await key(KEY_F6)
    check(room.quality == "Low" and not room.environment.glow_enabled and not room.environment.ssao_enabled,"viewport F6 switches actual preview Low")
    check(room.lights.all(func(l): return l.shadow_enabled),"preview Low preserves all three owned shadow flags")
    await key(KEY_F6)
    check(room.quality == "Balanced" and room.environment.glow_enabled and room.environment.ssao_enabled,"viewport F6 returns actual preview Balanced")
    await key(KEY_F7)
    check(not room.lamps_on and room.lights.all(func(l): return not l.visible),"viewport F7 disables actual room lights")
    var dark := true
    for mesh in room.models.find_children("*","MeshInstance3D",true,false):
        if mesh.get_meta("practical",false):
            for i in mesh.mesh.get_surface_count():
                var mat = mesh.get_active_material(i)
                if mat.emission_enabled and not is_zero_approx(mat.emission_energy_multiplier):dark=false
    check(dark,"F7 disables practical surface emission")
    await key(KEY_F7)
    check(room.lamps_on and room.lights.all(func(l): return l.visible),"viewport F7 restores room lights")
    var initial: bool = preview.player.flashlight_on
    # Feed the existing action through viewport, not a replacement flashlight.
    var action_event := InputEventAction.new()
    action_event.action = "flashlight"
    action_event.pressed = true
    get_viewport().push_input(action_event)
    await get_tree().process_frame
    action_event = InputEventAction.new()
    action_event.action = "flashlight"
    action_event.pressed = false
    get_viewport().push_input(action_event)
    check(preview.player.flashlight_on != initial,"viewport dispatch reaches production flashlight handler")
    await key(KEY_ESCAPE)
    check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE,"preview Escape releases mouse only")
    check(preview.status.text.contains("NOT public villa"),"preview states standalone scope")
    var events_after: Array = []
    for action in ["interact","flashlight","move_forward"]:
        events_after.append(str(InputMap.action_get_events(action)))
    check(events_before == events_after,"preview does not rewrite production input bindings")
    preview.queue_free()
    await get_tree().process_frame
    var stopped := AudioManager.stop_all()
    var start := Time.get_ticks_usec()
    while Time.get_ticks_usec()-start < 250000:
        await get_tree().process_frame
        OS.delay_msec(2)
    for i in 2:await get_tree().process_frame
    check(get_tree().get_nodes_in_group("sfx_players").is_empty(),"preview QA shutdown frees transient players")
    print("PREVIEW_INPUT_VERIFY ",JSON.stringify({"passed":passed,"failed":failed,"stopped_players":stopped,"scope":"actual standalone preview viewport events; not main menu, task chain or full game"}))
    get_tree().quit(0 if failed==0 else 1)
