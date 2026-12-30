extends "res://scripts/world/depot_reset/production_lab.gd"
## Playable combined-objective mission. Opt-in, isolated career; no default map change.
const DepotManager = preload("res://scripts/world/depot_reset/mission_manager.gd")
const DepotHUD = preload("res://scripts/world/depot_reset/mission_hud.gd")
const DepotDirector = preload("res://scripts/world/depot_reset/mission_director.gd")
const TelemetryRecorder = preload("res://scripts/telemetry/telemetry_recorder.gd")
const DefenseRuntime = preload("res://scripts/telemetry/defense_plan_runtime.gd")
const BotProf = preload("res://scripts/ai/bot_profile.gd")
const DepotGeometry = preload("res://scripts/world/depot_reset/geometry.gd")
const Ui := preload("res://scripts/ui/ui_kit.gd")
var gm: GameManager
var telemetry: Node
var director: Node
var hud: HUD
var results: ResultsScreen
var pause_menu: PauseMenu
var over := false

func _start_session(hostages: int,evidences: int) -> void:
    # The director owns RESCUE rules. Preserve the menu operation and squad choice.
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
    # Bot 学习 P1：重置图不经 main._start_run，记录器在此补装（与 main 同口径，
    # 只加装配、不改任何结算）。房间/掩体只从关卡现成数据组装。
    if TelemetryRecorder.enabled():
        telemetry = TelemetryRecorder.new()
        telemetry.name = "Telemetry"
        add_child(telemetry)
        var tmeta := _telemetry_meta()
        tmeta["map_id"] = "depot"
        tmeta["map_index"] = 1
        tmeta["mode"] = "北仓重置 · 封存行动"
        tmeta["op"] = GameState.op
        tmeta["seed"] = seed_value
        tmeta["difficulty"] = GameState.difficulty
        tmeta["bot_profile"] = BotProf.describe()
        var dp_rt := DefenseRuntime.new()
        dp_rt.setup("depot", GameState.defense_adaptation)
        tmeta["defense_plan"] = dp_rt.describe()
        tmeta["defense_adaptation"] = GameState.defense_adaptation
        telemetry.begin_round(tmeta)
        telemetry.bind_player(player)
        if has_meta("defense_assignment"):
            TelemetryRecorder.evt("station_assignment", get_meta("defense_assignment"))
    hud.show_briefing("北仓重置 · 封存行动\n制服全部嫌犯，搜集三处证据，将两名人质护送至西南撤离区后返回。\n人质只有在你八米内才会移动；误伤人质立即失败。\n试运行 · 本局不计入生涯成绩。")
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

## 遥测局元数据：房间/楼层/掩体只读关卡定义现成数据（geometry.read_data），
## 组装口径与 main._telemetry_meta 一致（bounds = [x0,x1,z0,z1]）。
func _telemetry_meta() -> Dictionary:
    var rooms: Array = []
    var covers: Array = []
    var d: Dictionary = DepotGeometry.read_data()
    var elev: Dictionary = {}
    for f in d.get("floors", []):
        elev[String(f.get("id", ""))] = float(f.get("elevation", 0.0))
    var room_rows: Array = []
    if d.get("rooms") is Array:
        room_rows = d["rooms"]
    elif d.get("rooms") is Dictionary:
        for rid in d["rooms"]:
            var rr: Dictionary = (d["rooms"] as Dictionary)[rid]
            rr = rr.duplicate()
            rr["id"] = String(rid)
            room_rows.append(rr)
    for r in room_rows:
        rooms.append({"id": String(r.get("id", "")), "floor_elev": elev.get(String(r.get("floor", "")), 0.0),
            "bounds": r.get("bounds", [])})
    var anchor_rows: Array = []
    if d.get("anchors") is Array:
        anchor_rows = d["anchors"]
    elif d.get("anchors") is Dictionary:
        for aid in d["anchors"]:
            var aa: Dictionary = (d["anchors"] as Dictionary)[aid]
            aa = aa.duplicate()
            aa["id"] = String(aid)
            anchor_rows.append(aa)
    for a in anchor_rows:
        if String(a.get("role", "")) == "cover":
            covers.append({"id": String(a.get("id", "")), "pos": a.get("position", [])})
    for cp in get_tree().get_nodes_in_group("cover_points"):
        var n := cp as Node3D
        if n != null:
            covers.append({"id": "cp_%d" % n.get_instance_id(),
                "pos": [n.global_position.x, n.global_position.y, n.global_position.z]})
    return {"rooms": rooms, "cover_points": covers}

func _finished(result: Dictionary) -> void:
    if telemetry != null:
        telemetry.finish_round(result)
        telemetry.queue_free()
        telemetry = null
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
    if game_flow:
        Engine.set_meta("depot_reset_launch", true)
    var error := get_tree().reload_current_scene()
    if error != OK:
        if game_flow:
            Engine.remove_meta("depot_reset_launch")
        push_error("Cannot restart depot: " + error_string(error))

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
    shade.color = Color(Ui.SCRIM, 0.97)
    shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    menu.add_child(shade)
    var box := VBoxContainer.new()
    box.position = Vector2(300,150)
    box.size = Vector2(680,360)
    box.add_theme_constant_override("separation",24)
    menu.add_child(box)
    var title := Label.new()
    title.text = "北仓重置 · 封存行动\n试运行 · 不计生涯（评级时间线未实玩校准）"
    title.theme_type_variation = &"TitleLabel"
    box.add_child(title)
    var start_button := Ui.button(box, "重新部署", -1, &"PrimaryButton")
    start_button.pressed.connect(_restart)
    # 2026-10-25 转正：从主菜单进来的人要能回主菜单（原先只有实验室口径的 退出游戏）
    var menu_button := Ui.button(box, "回主菜单", -1, &"PanelButton")
    menu_button.pressed.connect(func() -> void:
        get_tree().paused = false
        GameState.auto_start = false
        GameState.start_normal()
        if get_tree().change_scene_to_file("res://scenes/main.tscn") != OK:
            push_error("Cannot return to main menu"))
    var quit_button := Ui.button(box, "退出游戏", -1, &"PanelButton")
    quit_button.pressed.connect(AudioManager.request_quit)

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
