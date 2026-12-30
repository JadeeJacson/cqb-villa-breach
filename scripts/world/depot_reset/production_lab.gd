extends Node3D
## Experimental real-actor scene, NOT a validated mission. Requires full repository.
## No GameManager / Director / run_finished / rank record. Separate user directory.
const Builder = preload("res://scripts/world/depot_reset/production_builder.gd")
var player: Node3D
var display: Label
var started := false
var terminal := ""
var seed_value := 20261023
var game_flow := false
var _handled: Dictionary = {}
var rescued := 0
var evidence := 0
var total := 0

func _ready() -> void:
    # 2026-10-25 北仓槽位转正：主菜单选「北仓 · 重置」经 main.gd 重定向进来时
    # （Engine meta depot_reset_launch），允许跑在共享档案 —— 前提是任务自身挂
    # development_run（试运行不计生涯，par 未实玩校准），不会写制作人的真档案。
    # 直接开场景 / 走实验室 bootstrap 的老入口仍要求隔离档案，口径不变。
    game_flow = bool(Engine.get_meta("depot_reset_launch", false))
    if Engine.has_meta("depot_reset_launch"):
        Engine.remove_meta("depot_reset_launch")
    if not game_flow and (not bool(ProjectSettings.get_setting("application/config/use_custom_user_dir",false)) or ProjectSettings.get_setting("application/config/custom_user_dir_name","")!="VillaBreachDepotResetLab" or OS.get_user_data_dir().get_file()!="VillaBreachDepotResetLab"):
        push_error("Use tools/depot_reset/production_fixture.py; refusing shared career data")
        get_tree().quit(2)
        return
    var canvas := CanvasLayer.new()
    add_child(canvas)
    display = Label.new()
    display.position = Vector2(18,18)
    display.add_theme_font_size_override("font_size",18)
    canvas.add_child(display)
    display.text = "北仓 · 正在布置封存行动"
    var game_state := get_node("/root/GameState")
    game_state.mission = 1
    game_state.op = 0
    game_state.select_daily(false)
    if game_flow:
        seed_value = game_state.pending_seed
        game_state.prepare_bot_profile()
    else:
        game_state.with_buddy = true
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--depot-seed="):
            seed_value = int(arg.split("=")[1])
    var result: Dictionary = await Builder.initialize(self)
    if not result.ok:
        _reject(str(result.error))
        return
    # Both production dependencies are mandatory. Never silently substitute capsules.
    var player_script = load("res://scripts/player/player.gd")
    var buddy_script = load("res://scripts/ai/buddy.gd")
    if player_script==null or buddy_script==null or not player_script.can_instantiate() or not buddy_script.can_instantiate():
        _reject("Production player/buddy unavailable — STOPPED")
        return
    total = Builder.spawn_enemies(self,seed_value,game_state.diff_cfg())
    var hostage_count := Builder.spawn_hostages(self,seed_value)
    var evidence_count := Builder.spawn_evidence(self,seed_value)
    if total<1 or hostage_count!=2 or evidence_count!=3:
        _reject("Production spawn count failed — STOPPED")
        return
    # Resource loading can fail inside _ready even when script.new() succeeds.
    if not _check_actor_startup(total+hostage_count):
        return
    player = player_script.new()
    player.position = Builder.PLAYER_ENTRY
    add_child(player)
    if not _check_weapon_startup():
        return
    if game_state.with_buddy:
        var buddy = buddy_script.new()
        buddy.position = Builder.BUDDY_ENTRY
        add_child(buddy)
    if not _check_actor_startup(total+hostage_count+int(game_state.with_buddy)):
        return
    var bus := get_node("/root/EventBus")
    bus.enemy_died.connect(_enemy_handled)
    bus.enemy_arrested.connect(_enemy_handled)
    bus.hostage_rescued.connect(func(_h: Node) -> void: rescued+=1)
    bus.evidence_taken.connect(func(_e: Node) -> void: evidence+=1)
    bus.hostage_died.connect(func(_h: Node) -> void: terminal="FAILED / civilian casualty")
    bus.player_died.connect(func() -> void: terminal="FAILED / player down")
    _start_session(hostage_count,evidence_count)
    bus.level_ready.emit(total)
    bus.run_started.emit()
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    started = true
    print("DEPOT_PRODUCTION_LAB_STARTED seed=",seed_value," enemies=",total)
    _session_started()
    if "--depot-smoke" in OS.get_cmdline_user_args():
        await get_tree().create_timer(10).timeout
        print("DEPOT_PRODUCTION_LAB_SMOKE_END (not a mission acceptance)")
        get_tree().quit()

func _start_session(_hostages: int,_evidences: int) -> void:
    pass

func _session_started() -> void:
    pass

func _reject(reason: String) -> void:
    started = false
    terminal = reason
    display.text = "DEPOT STARTUP FAILED / " + reason
    push_error(display.text)
    if "--depot-smoke" in OS.get_cmdline_user_args():
        get_tree().quit(2)
    else:
        get_tree().paused = true

func _check_weapon_startup() -> bool:
    var manager = player.get("weapon_mgr")
    var director = manager.get("director") if manager!=null else null
    var view = director.get("view") if director!=null else null
    if director==null or view==null or not str(view.get("failure")).is_empty() or view.get("weapon")==null:
        _reject("Production FPS weapon assembly failed; legacy fallback not accepted")
        return false
    return true

func _collect_actor_startup(node: Node, report: Dictionary) -> void:
    if node.name=="SkinnedCharacter":
        report.count += 1
        var properties: Dictionary = {}
        for property in node.get_property_list():
            properties[String(property.name)] = true
        if not properties.has("movement_ready") or not bool(node.get("movement_ready")):
            var reason := str(node.get("load_failure")) if properties.has("load_failure") else "missing readiness contract"
            report.failures.append(str(node.get_path())+": "+reason)
    for child in node.get_children():
        _collect_actor_startup(child,report)

func _check_actor_startup(expected: int) -> bool:
    var report := {"count":0,"failures":[]}
    _collect_actor_startup(self,report)
    if int(report.count)!=expected:
        report.failures.append("SkinnedCharacter count %d, expected %d" % [int(report.count),expected])
    if not report.failures.is_empty():
        _reject("; ".join(PackedStringArray(report.failures)))
        return false
    return true

func _enemy_handled(enemy: Node) -> void:
    _handled[enemy.get_instance_id()] = true

func _process(_delta: float) -> void:
    if not started:
        return
    if terminal.is_empty() and _handled.size()==total and rescued==2 and evidence==3 and player.position.distance_to(Vector3(-18,0,21))<2.5:
        terminal="LAB OBJECTIVES COMPLETE — NOT A RANKED RESULT"
    display.text = "DEPOT RESET / REAL ACTOR LAB — UNACCEPTED\nseed %s | handled %d/%d | released %d/2 | evidence %d/3\nHP %d | %s\nF interact / Q E lean / X shout / F1 F2 Z buddy / Esc mouse\nReturn to southwest yard marker after objectives. No career scoring." % [seed_value,_handled.size(),total,rescued,evidence,int(player.hp),terminal if not terminal.is_empty() else str(player.current_interact_text)]
    # Objective completion is a lab counter, not proof of civilian escort/exfil logic.

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode==Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
    if event is InputEventKey and event.pressed and event.keycode==KEY_F5:
        get_tree().reload_current_scene()

func _exit_tree() -> void:
    var audio := get_node_or_null("/root/AudioManager")
    if audio!=null:
        audio.stop_all()
