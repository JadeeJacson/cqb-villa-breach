extends Node
const Runtime = preload("res://scripts/world/mall_reset/mall_reset_runtime.gd")
var passed := 0
var failed := 0
func check(ok: bool,label: String) -> void:
    if ok:passed+=1;print("PASS ",label)
    else:failed+=1;push_error("FAIL "+label)
func _ready() -> void:call_deferred("run",get_tree())
func run(tree: SceneTree) -> void:
    reparent(tree.root)
    GameState.mission = 0
    GameState.auto_start = true
    GameState.with_buddy = true
    GameState.difficulty = 2
    GameState.level_variant = 2
    GameState.pending_seed = 77889
    GameState.daily_mode = true
    var error := tree.change_scene_to_file("res://scenes/main.tscn")
    check(error==OK,"production main scene loads")
    var deadline := Time.get_ticks_msec()+60000
    while Time.get_ticks_msec()<deadline:
        if tree.current_scene is Runtime and tree.current_scene.build_finished:break
        await tree.process_frame
    var runtime := tree.current_scene as Runtime
    if runtime==null or not runtime.build_finished or not runtime.nav_ready:
        check(false,"mall did not become playable within the startup budget")
        finish()
        return
    check(Engine.has_meta("mall_cli_consumed") and GameState.mission==3,"native --mall flag selects mall from default settings exactly once")
    check(runtime.nav_ready and runtime.use_game_settings,"normal mall selection routes to reset not old builder")
    check(runtime.enemies.size()==16 and runtime.buddy!=null,"nightmare difficulty spawns all 16 and buddy settings honored")
    check(not runtime.daily_key.is_empty() and runtime.encounter_seed==77889,"daily identity and seed preserved")
    check(runtime.get_node("MallSun").light_energy<.3,"rain-night selects dim exterior lighting")
    # Return to the shared front menu. No hidden map should be built there.
    runtime.interface.back_to_menu()
    var front := await wait_for_menu(tree,runtime.get_instance_id())
    check(front!=null and front.player==null and front.map==null and not front.level_ready,"return to menu has no live world")
    check(not tree.paused,"menu scene is not stranded paused")
    check(front!=null and front.menu._sel_values[0].text.contains("商场"),"normal action selector remains on mall")
    if front==null:
        finish()
        return
    GameState.mission = 0
    GameState.auto_start = false
    var previous := front.get_instance_id()
    check(tree.change_scene_to_file("res://scenes/main.tscn")==OK,"mall launcher allows selecting another map")
    var main := await wait_for_menu(tree,previous)
    check(main!=null and main.map==null and GameState.mission==0,"consumed launcher flag does not trap user in mall")
    finish()

func finish() -> void:
    print("MALL_PRODUCTION_ENTRY passed=%d failed=%d" % [passed,failed])
    AudioManager.request_quit(0 if failed==0 else 1)

func wait_for_menu(tree: SceneTree, previous: int) -> Node:
    var deadline := Time.get_ticks_msec()+20000
    while Time.get_ticks_msec()<deadline:
        var current := tree.current_scene
        if current!=null and current.get_instance_id()!=previous and current.scene_file_path=="res://scenes/main.tscn" and current.get("menu") is MainMenu:
            return current
        await tree.process_frame
    return null
