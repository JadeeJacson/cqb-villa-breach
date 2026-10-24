extends Node
## External driver: load from an empty --path, with the actual exported --main-pack.
const Runtime = preload("res://scripts/world/mall_reset/mall_reset_runtime.gd")
var passed := 0
var failed := 0
func check(ok: bool, label: String) -> void:
    if ok:passed+=1;print("PASS ",label)
    else:failed+=1;push_error("FAIL "+label)
func _ready() -> void:call_deferred("run")
func run() -> void:
    reparent(get_tree().root)
    process_mode = Node.PROCESS_MODE_ALWAYS
    check(not FileAccess.file_exists("res://scripts/main.gd"),"running imported pack, not loose source")
    check(FileAccess.file_exists("res://data/characters/ragdoll_v2.json"),"packed production death profile exists")
    GameState.mission = 3
    GameState.difficulty = 1
    GameState.with_buddy = true
    GameState.level_variant = 1
    GameState.pending_seed = 20261024
    GameState.daily_mode = false
    GameState.auto_start = true
    check(get_tree().change_scene_to_file("res://scenes/main.tscn")==OK,"packed production main scene loads")
    while not get_tree().current_scene is Runtime:await get_tree().process_frame
    var runtime: Node3D = get_tree().current_scene
    if not runtime.build_finished:await runtime.built
    runtime.persist_records = false
    check(runtime.nav_ready and runtime.failure.is_empty(),"packed runtime builds and publishes nav")
    if not runtime.nav_ready:AudioManager.request_quit(1);return
    check(runtime.stats.source_assets_verified==9,"all packed original source bytes verified")
    check(runtime.stats.dressing.real_model_instances==116,"all imported model instances created from pack")
    check(runtime.doors.size()==78 and runtime.stats.cover_points>=16,"packed doors and cover exist")
    check(runtime.player!=null and runtime.buddy!=null and runtime.enemies.size()==12,"real standard duo action spawned")
    for enemy in runtime.enemies:
        check(enemy._rig.actor!=null and enemy._rig.actor.movement_ready,"packed enemy skin and movement initialized")
    check(runtime.buddy._rig.actor!=null and runtime.buddy._rig.actor.movement_ready,"packed buddy skin and movement initialized")
    runtime.player.set_physics_process(false)
    runtime.buddy.set_physics_process(false)
    for enemy in runtime.enemies:enemy.set_physics_process(false)
    runtime.interface.pause()
    check(get_tree().paused and not runtime.hud.visible,"packed action pause hides HUD")
    runtime.interface.resume()
    check(not get_tree().paused and runtime.hud.visible,"packed action resumes HUD")
    runtime.interface.show_map()
    check(get_tree().paused and runtime.interface.map_panel.visible and not runtime.hud.visible,"packed floorplan pauses cleanly")
    runtime.interface.resume()
    var victim: Enemy = runtime.enemies[-1]
    victim.take_damage(9999.0,false,runtime.player.global_position,runtime.player,"chest")
    check(victim.state==Enemy.State.DEAD,"packed actual damage kills enemy")
    check(is_instance_valid(victim._rig.death_ragdoll) and is_instance_valid(victim._rig.death_presenter) and victim._rig.death_presenter.started,"packed production death presentation starts")
    for enemy in runtime.enemies:
        if enemy!=victim:enemy.state=Enemy.State.SURRENDER
    runtime.evidence[0].take()
    runtime.evidence[1].take()
    runtime.player.position = runtime.anchor("mall.a.exit")
    check(not runtime.can_extract(runtime.player.position),"packed surrender cannot bypass arrest")
    for enemy in runtime.enemies:
        if enemy!=victim:enemy.arrest()
    check(runtime.can_extract(runtime.player.position),"packed arrests plus evidence unlock exit")
    runtime._process(0.0)
    check(runtime.mission_won and runtime.interface.result_panel.visible and not runtime.hud.visible,"packed runtime shows actual win debrief")
    runtime.interface.retry()
    await get_tree().scene_changed
    runtime = get_tree().current_scene
    if not runtime.build_finished:await runtime.built
    runtime.persist_records = false
    check(runtime.nav_ready and runtime.encounter_seed==20261024,"packed same-seed retry rebuilds action")
    check(runtime.buddy!=null and runtime.enemies.size()==12 and not runtime.mission_over,"packed retry preserves settings and clears result")
    runtime.interface.back_to_menu()
    await get_tree().scene_changed
    runtime = get_tree().current_scene
    if not runtime.build_finished:await runtime.built
    check(runtime.in_menu and runtime.player==null and runtime.interface.menu!=null,"packed return menu has no hidden combat")
    check(not get_tree().paused,"packed return menu is not stranded paused")
    GameState.mission = 0
    GameState.auto_start = false
    check(get_tree().change_scene_to_file("res://scenes/main.tscn")==OK,"packed default action scene loads")
    await get_tree().scene_changed
    var default_main: Node3D = get_tree().current_scene
    while not default_main.level_ready:await get_tree().process_frame
    check(default_main.menu!=null and default_main.mode==default_main.Mode.MENU,"packed default villa builds and shows real main menu")
    check(default_main.menu.visible,"packed default menu is visible")
    print("MALL_PACK_RUNTIME passed=%d failed=%d" % [passed,failed])
    AudioManager.request_quit(0 if failed==0 else 1)
