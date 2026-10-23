extends Node3D
## Experimental real-actor scene, NOT a validated mission. Requires full repository.
## No GameManager / Director / run_finished / rank record. Separate user directory.
const Builder = preload("res://scripts/world/depot_reset/production_builder.gd")
var player: Node3D
var display: Label
var started := false
var terminal := ""
var seed_value := 20261023
var _handled: Dictionary = {}
var rescued := 0
var evidence := 0
var total := 0

func _ready() -> void:
    if OS.get_user_data_dir().get_file()!="VillaBreachDepotResetLab":
        push_error("Use tools/depot_reset/production_fixture.py; refusing shared career data")
        get_tree().quit(2)
        return
    var canvas := CanvasLayer.new()
    add_child(canvas)
    display = Label.new()
    display.position = Vector2(18,18)
    display.add_theme_font_size_override("font_size",18)
    canvas.add_child(display)
    display.text = "DEPOT RESET — UNACCEPTED REAL-ACTOR LAB / building"
    var game_state := get_node("/root/GameState")
    game_state.mission = 1
    game_state.op = 0
    game_state.daily_mode = false
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--depot-seed="):
            seed_value = int(arg.split("=")[1])
    var result: Dictionary = await Builder.initialize(self)
    if not result.ok:
        display.text = str(result.error)
        return
    # Both production dependencies are mandatory. Never silently substitute capsules.
    var player_script = load("res://scripts/player/player.gd")
    var buddy_script = load("res://scripts/ai/buddy.gd")
    if player_script==null or buddy_script==null or not player_script.can_instantiate() or not buddy_script.can_instantiate():
        display.text = "Production player/buddy unavailable — STOPPED"
        return
    total = Builder.spawn_enemies(self,seed_value,game_state.diff_cfg())
    if total<1 or Builder.spawn_hostages(self,seed_value)<0 or Builder.spawn_evidence(self,seed_value)<0:
        display.text = "Production actor dependency failed — STOPPED"
        get_tree().paused = true
        return
    player = player_script.new()
    player.position = Builder.PLAYER_ENTRY
    add_child(player)
    var buddy = buddy_script.new()
    buddy.position = Builder.BUDDY_ENTRY
    add_child(buddy)
    var bus := get_node("/root/EventBus")
    bus.enemy_died.connect(_enemy_handled)
    bus.enemy_arrested.connect(_enemy_handled)
    bus.hostage_rescued.connect(func(_h: Node) -> void: rescued+=1)
    bus.evidence_taken.connect(func(_e: Node) -> void: evidence+=1)
    bus.hostage_died.connect(func(_h: Node) -> void: terminal="FAILED / civilian casualty")
    bus.player_died.connect(func() -> void: terminal="FAILED / player down")
    bus.level_ready.emit(total)
    bus.run_started.emit()
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    started = true
    print("DEPOT_PRODUCTION_LAB_STARTED seed=",seed_value," enemies=",total)
    if "--depot-smoke" in OS.get_cmdline_user_args():
        await get_tree().create_timer(10).timeout
        print("DEPOT_PRODUCTION_LAB_SMOKE_END (not a mission acceptance)")
        get_tree().quit()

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
