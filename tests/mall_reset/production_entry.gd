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
    while not tree.current_scene is Runtime:await tree.process_frame
    var runtime: Node3D = tree.current_scene
    if not runtime.build_finished:await runtime.built
    check(Engine.has_meta("mall_cli_consumed") and GameState.mission==3,"native --mall flag selects mall from default settings exactly once")
    check(runtime.nav_ready and runtime.use_game_settings,"normal mall selection routes to reset not old builder")
    check(runtime.enemies.size()==16 and runtime.buddy!=null,"nightmare difficulty spawns all 16 and buddy settings honored")
    check(not runtime.daily_key.is_empty() and runtime.encounter_seed==77889,"daily identity and seed preserved")
    check(runtime.get_node("MallSun").light_energy<.3,"rain-night selects dim exterior lighting")
    # Return to actual mall menu, without starting a hidden actor simulation behind UI.
    runtime.interface.back_to_menu()
    while tree.current_scene==runtime:await tree.process_frame
    while not tree.current_scene is Runtime:await tree.process_frame
    runtime=tree.current_scene
    if not runtime.build_finished:await runtime.built
    check(runtime.in_menu and runtime.player==null and runtime.interface.menu!=null,"return to menu has no live player or combat")
    check(not tree.paused,"menu scene is not stranded paused")
    check(runtime.interface.menu._sel_values[0].text.contains("商场"),"normal action selector remains on mall")
    GameState.mission = 0
    GameState.auto_start = false
    check(tree.change_scene_to_file("res://scenes/main.tscn")==OK,"mall launcher allows selecting another map")
    await tree.scene_changed
    var main: Node3D = tree.current_scene
    if main is Runtime:
        check(false,"consumed --mall flag must not force another mall load")
    else:
        while not main.level_ready:await tree.process_frame
        check(main.menu!=null and GameState.mission==0,"consumed launcher flag does not trap user in mall")
    print("MALL_PRODUCTION_ENTRY passed=%d failed=%d" % [passed,failed])
    AudioManager.request_quit(0 if failed==0 else 1)
