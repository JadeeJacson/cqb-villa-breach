extends CanvasLayer
## Presentation/input only. World simulation remains pausable; panels still process.
const Ui = preload("res://scripts/ui/ui_kit.gd")
var runtime: Node3D
var pause_menu: PauseMenu
var menu: MainMenu
var result_panel: PanelContainer
var result_label: Label
var cross: Label
var map_panel: PanelContainer
var floorplan: Control
var _starting := false
var _scene_pending := false
var _root: Control

func _ready() -> void:
    layer = 30
    process_mode = Node.PROCESS_MODE_ALWAYS
    _root = Control.new()
    _root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_root)
    pause_menu = PauseMenu.new()
    add_child(pause_menu)
    pause_menu.resume_requested.connect(resume)
    pause_menu.restart_requested.connect(retry)
    pause_menu.menu_requested.connect(back_to_menu)
    pause_menu.fullscreen_requested.connect(toggle_fullscreen)
    result_panel = PanelContainer.new()
    result_panel.name = "MallDebrief"
    result_panel.position = Vector2(320,208)
    result_panel.size = Vector2(640,304)
    result_panel.add_theme_stylebox_override("panel",Ui.panel_style(Color("121c26"),Ui.PANEL_EDGE,2,24))
    _root.add_child(result_panel)
    var col := VBoxContainer.new()
    col.add_theme_constant_override("separation",16)
    result_panel.add_child(col)
    result_label = Label.new()
    Ui.ink(result_label,22,Color("eef1e6"))
    result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    col.add_child(result_label)
    for title in ["重试本次部署","返回行动菜单"]:
        var button := Ui.button(col,title,18)
        button.custom_minimum_size.y = 48
        button.pressed.connect(retry if title=="重试本次部署" else back_to_menu)
    result_panel.hide()
    _make_map()
    cross = Label.new()
    cross.text = "+"
    cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    cross.position = Vector2(638,348)
    cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
    Ui.ink(cross,20,Color.WHITE)
    _root.add_child(cross)

func show_menu() -> void:
    runtime.in_menu = true
    runtime.hud.hide()
    cross.hide()
    result_panel.hide()
    menu = MainMenu.new()
    add_child(menu)
    menu.start_requested.connect(_start)
    menu.tdm_requested.connect(func() -> void: _open_tdm.call_deferred())
    menu.quit_requested.connect(AudioManager.request_quit)
    menu.environment_requested.connect(func():_scene("res://scenes/dev/villa_art_slice.tscn"))
    menu.labs_requested.connect(func():
        Engine.set_meta("lab_hub_from_game",true)
        _scene("res://scenes/labs/lab_hub.tscn"))
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _open_tdm() -> void:
    if _scene_pending:return
    _scene_pending = true
    get_tree().paused = false
    var error := LoadingGate.transition("res://scenes/tdm/match.tscn", "团队死斗 · 5v5 · 运输船")
    if error != OK:
        preload("res://scripts/tdm/tdm_settings.gd").cancel_training_request()
        _scene_pending = false
        LoadingGate.finish()
        push_error("Cannot open team deathmatch from mall: " + str(error))

func _start(daily: bool) -> void:
    if _starting:return
    _starting = true
    GameState.daily_mode = daily
    GameState.daily_seed = int(Time.get_date_string_from_system().replace("-","")) if daily else 0
    GameState.pending_seed = GameState.daily_seed if daily else randi()
    if GameState.mission!=3:
        GameState.auto_start = true
        _scene("res://scenes/main.tscn")
        return
    # Do not let the menu activation click become a shot or a large look delta.
    while Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
        await get_tree().process_frame
    await get_tree().process_frame
    Input.flush_buffered_events()
    menu.queue_free()
    menu = null
    runtime.start_action(true)
    runtime._process(0.0)
    runtime.hud.show()
    cross.show()

func show_result(result: Dictionary, saved: bool) -> void:
    runtime.hud.hide()
    cross.hide()
    result_label.text = ("行动完成 · 已安全撤离" if result.won else "行动失败 · 队员阵亡")
    result_label.text += "\n用时 %.1f 秒 · 证物 %d/2 · 上铐 %d · 击毙 %d" % [result.elapsed,result.evidence,result.arrests,result.kills]
    result_label.text += "\n%s · %s · 种子 %d" % [result.difficulty_name,"双人小队" if result.buddy else "单人",result.seed]
    result_label.text += "\n"+("已保存新商场独立记录，不计入旧图评级。" if saved else "检查模式／记录未写入；未修改旧图档案。")
    result_panel.show()

func pause() -> void:
    if not runtime.build_finished or runtime.in_menu or runtime.mission_over or runtime.player==null:return
    GameState.save_settings()
    get_tree().paused = true
    pause_menu.visible = true
    runtime.hud.hide()
    cross.hide()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func resume() -> void:
    get_tree().paused = false
    pause_menu.visible = false
    map_panel.hide()
    cross.visible = not runtime.in_menu and not runtime.mission_over
    runtime.hud.visible = cross.visible
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if cross.visible else Input.MOUSE_MODE_VISIBLE

func retry() -> void:
    if not runtime.build_finished:return
    Engine.set_meta("mall_reset_launch",runtime.use_game_settings)
    Engine.set_meta("mall_reset_seed",runtime.encounter_seed)
    Engine.set_meta("mall_reset_daily",runtime.daily_key)
    _scene("res://scenes/dev/mall_reset.tscn")

func back_to_menu() -> void:
    GameState.auto_start = false
    Engine.set_meta("mall_reset_launch",true)
    Engine.set_meta("mall_reset_show_menu",true)
    _scene("res://scenes/dev/mall_reset.tscn")

func toggle_fullscreen() -> void:
    var window := get_window()
    GameState.fullscreen = window.mode!=Window.MODE_FULLSCREEN
    window.mode = Window.MODE_FULLSCREEN if GameState.fullscreen else Window.MODE_WINDOWED
    GameState.save_settings()
    pause_menu.refresh_fullscreen_label()

func _scene(path: String) -> void:
    if _scene_pending:return
    _scene_pending = true
    # Keep the viewport alive until the input/button dispatch has returned.
    # change_scene_to_file removes this interface from the tree immediately.
    _commit_scene.call_deferred(path)

func _commit_scene(path: String) -> void:
    var tree := get_tree()
    if tree==null:return
    tree.paused = false
    var error := tree.change_scene_to_file(path)
    if error!=OK:
        _scene_pending = false
        push_error("Mall scene change failed: "+str(error))

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_M:
                if map_panel.visible:resume()
                else:show_map()
            KEY_ESCAPE:
                if get_tree().paused:resume()
                else:pause()
            KEY_F6:
                if not runtime.in_menu:retry()
            KEY_F9:back_to_menu()
            KEY_F11:toggle_fullscreen()
            KEY_F5:
                if runtime.player!=null and not runtime.in_menu and not runtime.mission_over and not get_tree().paused:GameState.cycle_tactics()
            _:return
        get_viewport().set_input_as_handled()

func _make_map() -> void:
    map_panel = PanelContainer.new()
    map_panel.name = "MallFloorplan"
    map_panel.position = Vector2(160,72)
    map_panel.size = Vector2(960,576)
    map_panel.add_theme_stylebox_override("panel",Ui.panel_style(Color("111b25"),Ui.PANEL_EDGE,2,20))
    _root.add_child(map_panel)
    var col := VBoxContainer.new()
    map_panel.add_child(col)
    floorplan = preload("res://scripts/world/mall_reset/mall_reset_floorplan.gd").new()
    floorplan.runtime = runtime
    floorplan.custom_minimum_size = Vector2(900,480)
    col.add_child(floorplan)
    var row := HBoxContainer.new()
    col.add_child(row)
    for title in ["↓ 下一层","↑ 上一层","关闭并继续 · M / Esc"]:
        var b := Ui.button(row,title,18)
        b.custom_minimum_size = Vector2(0,44)
        b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        match title:
            "↓ 下一层":b.pressed.connect(func():floorplan.floor_index=posmod(floorplan.floor_index-1,4);floorplan.queue_redraw())
            "↑ 上一层":b.pressed.connect(func():floorplan.floor_index=posmod(floorplan.floor_index+1,4);floorplan.queue_redraw())
            _:b.pressed.connect(resume)
    map_panel.hide()

func show_map() -> void:
    if not runtime.build_finished or runtime.in_menu or runtime.mission_over or runtime.player==null:return
    if pause_menu.visible:return
    var y: float = runtime.player.position.y
    floorplan.floor_index = 0 if y < -1.6 else (1 if y<2.1 else (2 if y<6.3 else 3))
    floorplan.queue_redraw()
    get_tree().paused = true
    map_panel.show()
    runtime.hud.hide()
    cross.hide()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
