extends Node
const Runtime = preload("res://scripts/world/mall_reset/mall_reset_runtime.gd")
var passed := 0
var failed := 0
func check(ok: bool,label: String) -> void:
    if ok:passed+=1;print("PASS ",label)
    else:failed+=1;push_error("FAIL "+label)
func _ready() -> void:
    var runtime := Runtime.new()
    runtime.in_menu = true
    runtime.spawn_hostiles = false
    add_child(runtime)
    await runtime.built
    GameState.mission = 3
    GameState.with_buddy = false
    check(runtime.player==null and runtime.interface.menu!=null,"real mall menu has no player")
    var event := InputEventMouseButton.new()
    event.button_index = MOUSE_BUTTON_LEFT
    event.pressed = true
    event.button_mask = MOUSE_BUTTON_MASK_LEFT
    Input.parse_input_event(event)
    Input.flush_buffered_events()
    check(Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT),"fixture carries real pressed mouse button mask")
    runtime.interface._start(false)
    for i in 3:await get_tree().process_frame
    check(runtime.player==null,"held menu click cannot spawn a firing player")
    runtime.interface._start(false)
    check(runtime.player==null,"duplicate start while click held is ignored")
    event.pressed = false
    event.button_mask = 0
    Input.parse_input_event(event)
    Input.flush_buffered_events()
    for i in 8:await get_tree().process_frame
    check(runtime.player!=null and runtime.interface.menu==null,"releasing activation click starts one real action")
    check(runtime.shots==0 and runtime.player.weapon_mgr.current().ammo_in_mag==runtime.player.weapon_mgr.current().data.mag_size,"menu activation does not discharge weapon")
    print("MALL_START_INPUT passed=%d failed=%d" % [passed,failed])
    AudioManager.request_quit(0 if failed==0 else 1)
