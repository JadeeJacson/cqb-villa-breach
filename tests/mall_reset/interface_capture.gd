extends Node
const Runtime = preload("res://scripts/world/mall_reset/mall_reset_runtime.gd")
var output := ""
func shot(name: String) -> void:
    for i in 4:await get_tree().process_frame
    await RenderingServer.frame_post_draw
    var error := get_viewport().get_texture().get_image().save_png(output+"/"+name+".png")
    if error!=OK:push_error("Interface capture failed");get_tree().quit(1)
    print("CAPTURED ",name)
func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    output = OS.get_environment("MALL_CAPTURE_DIR")
    if output.is_empty():get_tree().quit(2);return
    DirAccess.make_dir_recursive_absolute(output)
    var runtime := Runtime.new()
    runtime.in_menu = true
    runtime.use_game_settings = true
    runtime.spawn_hostiles = false
    GameState.mission = 3
    GameState.level_variant = 1
    GameState.with_buddy = true
    add_child(runtime)
    await runtime.built
    if not runtime.nav_ready:get_tree().quit(1);return
    var ui: CanvasLayer = runtime.interface
    await shot("07-menu")
    ui._start(false)
    for i in 8:await get_tree().process_frame
    # Layout capture: enemies deliberately absent; not a combat or clearance claim.
    runtime.player.set_physics_process(false)
    runtime.player.set_process(false)
    runtime.player.position = Vector3(-3,.08,8)
    runtime.player.cam.look_at(Vector3(-8,1.7,-5))
    runtime.buddy.set_order(Buddy.Order.HOLD)
    ui.pause()
    await shot("08-pause")
    ui.resume()
    ui.show_map()
    for i in 4:
        ui.floorplan.floor_index=i
        ui.floorplan.queue_redraw()
        await shot("09-plan-"+str(i))
    ui.resume()
    runtime.persist_records = false
    runtime.finish(false)
    await shot("10-debrief-loss")
    var result: Dictionary = runtime.result.duplicate(true)
    result.won=true
    result.evidence=2
    result.arrests=6
    result.elapsed=280.0
    ui.show_result(result,false)
    await shot("11-debrief-layout-win")
    get_tree().quit()
