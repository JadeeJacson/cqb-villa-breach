extends "res://scripts/world/depot_reset/production_lab.gd"
## Playable combined-objective mission. Opt-in, isolated career; no default map change.
const DepotManager = preload("res://scripts/world/depot_reset/mission_manager.gd")
const DepotHUD = preload("res://scripts/world/depot_reset/mission_hud.gd")
const DepotDirector = preload("res://scripts/world/depot_reset/mission_director.gd")
var gm: GameManager
var director: Node
var hud: HUD
var results: ResultsScreen
var pause_menu: PauseMenu
var over := false

func _start_session(hostages: int,evidences: int) -> void:
    GameState.op = 1
    GameState.with_buddy = true
    # 2026-10-25 北仓槽位转正：试运行不计生涯（与双环旅馆经 motel_ring 场景同款语义）——
    # 封存行动的评级时间线是初始设计值未实玩校准，写进真档案就是冒充验收。
    # 校准后摘掉这行即可归入正式生涯。
    set_meta("development_run",true)
    gm = DepotManager.new()
    add_child(gm)
    director = DepotDirector.new()
    add_child(director)
    director.setup_depot(self,gm)
    gm.director = director
    hud = DepotHUD.new()
    hud.manager = gm
    add_child(hud)
    hud.bind_player(player)
    hud.visible = true
    var post := PostFX.new()
    post.hud = hud
    add_child(post)
    results = ResultsScreen.new()
    results.process_mode = Node.PROCESS_MODE_ALWAYS
    add_child(results)
    results.restart_requested.connect(_restart)
    results.menu_requested.connect(_return_to_game)
    pause_menu = PauseMenu.new()
    add_child(pause_menu)
    pause_menu.resume_requested.connect(_resume)
    pause_menu.restart_requested.connect(_restart)
    pause_menu.menu_requested.connect(_return_to_game)
    pause_menu.fullscreen_requested.connect(_fullscreen)
    EventBus.run_finished.connect(_finished)
    gm.begin(total,hostages,evidences)
    hud.show_briefing("北仓重置 · 封存行动\n制服全部嫌犯，搜集三处证据，将两名人质护送至西南撤离区后返回。\n人质只有在你八米内才会移动；误伤人质立即失败。\n独立生涯测试入口 · 评级时间线为初始设计值，尚未实玩校准。")
    display.visible = false
    AudioManager.start_ambient()

func _session_started() -> void:
    print("DEPOT_MISSION_STARTED seed=",seed_value)
    if "--depot-mission-smoke" in OS.get_cmdline_user_args():
        await get_tree().create_timer(10).timeout
        print("DEPOT_MISSION_SMOKE_END")
        get_tree().quit()
    if "--depot-mission-contract" in OS.get_cmdline_user_args():
        call_deferred("_contract")

    if "--depot-combat-contract" in OS.get_cmdline_user_args():
        var combat_test = load("res://scripts/world/depot_reset/combat_contract.gd").new()
        add_child(combat_test)
        combat_test.run(self)
    if "--depot-buddy-contract" in OS.get_cmdline_user_args():
        var buddy_test = load("res://scripts/world/depot_reset/buddy_contract.gd").new()
        add_child(buddy_test)
        buddy_test.run(self)
    if "--depot-player-contract" in OS.get_cmdline_user_args():
        var route_test = load("res://scripts/world/depot_reset/player_contract.gd").new()
        add_child(route_test)
        route_test.run(self)
    if "--depot-flow-contract" in OS.get_cmdline_user_args():
        var flow = load("res://scripts/world/depot_reset/flow_contract.gd").new()
        add_child(flow)
        flow.run(self)
    if "--depot-capture" in OS.get_cmdline_user_args():
        var capture = load("res://scripts/world/depot_reset/capture.gd").new()
        add_child(capture)
        capture.run(self)

func _process(_delta: float) -> void:
    pass # Mission Director owns completion. Never run the lab release-count rule.

func _finished(result: Dictionary) -> void:
    over = true
    result.scenario = "北仓重置 · 封存行动"
    result["depot_reset"] = true
    result["evacuated"] = director.evacuated
    result["par_s"] = 480
    result["par_calibrated"] = false
    hud.visible = false
    results.show_result(result)
    get_tree().paused = true

func _resume() -> void:
    pause_menu.visible = false
    get_tree().paused = false
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _restart() -> void:
    get_tree().paused = false
    Engine.time_scale = 1.0
    get_tree().reload_current_scene()

func _return_to_game() -> void:
    get_tree().paused = true
    pause_menu.visible = false
    results.visible = false
    hud.visible = false
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    var menu := CanvasLayer.new()
    menu.layer = 60
    menu.process_mode = Node.PROCESS_MODE_ALWAYS
    add_child(menu)
    var shade := ColorRect.new()
    shade.color = Color(.025,.035,.045,.97)
    shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    menu.add_child(shade)
    var box := VBoxContainer.new()
    box.position = Vector2(300,150)
    box.size = Vector2(680,360)
    box.add_theme_constant_override("separation",24)
    menu.add_child(box)
    var title := Label.new()
    title.text = "北仓重置 · 封存行动\n试运行 · 不计生涯（评级时间线未实玩校准）"
    title.add_theme_font_size_override("font_size",28)
    box.add_child(title)
    var start_button := Button.new()
    start_button.text = "重新部署"
    start_button.pressed.connect(_restart)
    box.add_child(start_button)
    # 2026-10-25 转正：从主菜单进来的人要能回主菜单（原先只有实验室口径的 退出游戏）
    var menu_button := Button.new()
    menu_button.text = "回主菜单"
    menu_button.pressed.connect(func() -> void:
        get_tree().paused = false
        GameState.auto_start = false
        GameState.pending_seed = randi()
        if get_tree().change_scene_to_file("res://scenes/main.tscn") != OK:
            push_error("Cannot return to main menu"))
    box.add_child(menu_button)
    var quit_button := Button.new()
    quit_button.text = "退出游戏"
    quit_button.pressed.connect(AudioManager.request_quit)
    box.add_child(quit_button)

func _fullscreen() -> void:
    GameState.fullscreen = not GameState.fullscreen
    get_window().mode = Window.MODE_FULLSCREEN if GameState.fullscreen else Window.MODE_WINDOWED
    pause_menu.refresh_fullscreen_label()

func _unhandled_input(event: InputEvent) -> void:
    if not started or over:
        return
    if event is InputEventKey and event.pressed and event.keycode==KEY_F11:
        _fullscreen()
        return
    if event.is_action_pressed("ui_cancel"):
        pause_menu.visible = true
        get_tree().paused = true
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    if event is InputEventKey and event.pressed and event.keycode==KEY_F5:
        _restart()

func _contract() -> void:
    var test = load("res://scripts/world/depot_reset/mission_contract.gd").new()
    add_child(test)
    await test.run(self)
