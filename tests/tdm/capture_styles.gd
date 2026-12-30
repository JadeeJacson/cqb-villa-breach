extends Node

const Styles = preload("res://scripts/tdm/combat_style.gd")
var output := ""
var _measuring := false
var frame_ms: Array[float] = []


func _process(delta: float) -> void:
    if _measuring:
        frame_ms.append(delta * 1000.0)


func frame_metrics() -> Dictionary:
    if frame_ms.is_empty():
        return {"rendered": false}
    var sorted := frame_ms.duplicate()
    sorted.sort()
    var total := 0.0
    for value in sorted:
        total += value
    var p99: float = sorted[mini(sorted.size() - 1, int(ceil(sorted.size() * 0.99)) - 1)]
    return {"rendered": true, "frames": sorted.size(), "mean_fps": 1000.0 * sorted.size() / maxf(total, 0.001),
        "p99_frame_ms": p99, "worst_frame_ms": sorted[-1]}


func _ready() -> void:
    run.call_deferred()


func settle(count: int = 8) -> void:
    for frame in count:
        await get_tree().process_frame


func capture(name: String) -> void:
    await settle()
    await RenderingServer.frame_post_draw
    var error := get_viewport().get_texture().get_image().save_png(output.path_join(name + ".png"))
    if error != OK:
        push_error("Cannot save rendered frame: " + str(error))


func click(control: Control) -> void:
    var event := InputEventMouseButton.new()
    event.button_index = MOUSE_BUTTON_LEFT
    event.position = control.get_global_rect().get_center()
    event.pressed = true
    Input.parse_input_event(event)
    await settle(2)
    event = event.duplicate()
    event.pressed = false
    Input.parse_input_event(event)
    await settle()


func run() -> void:
    output = OS.get_environment("TDM_CAPTURE_DIR")
    # 生涯护栏：本工具会真的打完两局并写 TdmCareer。必须在重定向的 APPDATA 下跑
    # （外层设置 APPDATA=<工程外目录> 且带 TDM_CAPTURE_APPDATA=1），否则直接拒绝，
    # 不许再污染真实存档（2026-11-17 已发生一次并手工恢复）。
    if OS.get_environment("TDM_CAPTURE_APPDATA") != "1" or output.is_empty() \
            or DisplayServer.get_name() == "headless":
        push_error("Capture requires a window, TDM_CAPTURE_DIR, redirected APPDATA and TDM_CAPTURE_APPDATA=1")
        get_tree().quit(1)
        return
    var menu := MainMenu.new()
    add_child(menu)
    menu._tdm_panel.open_panel()
    await settle()
    await click(menu._tdm_panel._style_buttons[0])
    await capture("01-classic-setup")
    await click(menu._tdm_panel._style_buttons[1])
    await capture("02-mobile-setup")
    menu.queue_free()
    await settle()
    for style: String in Styles.STYLES:
        var game: Node3D = load("res://scenes/tdm/match.tscn").instantiate()
        game.config = {"style": style, "map": "cargo", "mode": "tdm", "time_limit": 600, "perks": ["", "", ""]}
        get_tree().root.add_child(game)
        get_tree().current_scene = game
        var began := Time.get_ticks_msec()
        while game.phase == "loading" and Time.get_ticks_msec() - began < 45000:
            await get_tree().process_frame
        if game.phase != "running":
            push_error("Rendered match did not start: " + style)
            get_tree().quit(1)
            return
        await capture(style + "-03-spawn")
        # 正常规则：等出生保护自然到期再行动，不用加长保护摆拍。
        var guarded := Time.get_ticks_msec()
        while game.player.spawn_protection > 0.0 and Time.get_ticks_msec() - guarded < 5000:
            await get_tree().physics_frame
        game.player.position = Vector3(-4.8, 0.3, 14.0)
        game.player._yaw = 0.0
        Input.action_press("move_forward")
        for frame in 45:
            await get_tree().physics_frame
        Input.action_release("move_forward")
        Input.action_press("aim")
        await capture(style + "-04-aim-input")
        Input.action_release("aim")
        game.overview.make_current()
        await capture(style + "-05-arena")
        game.player.cam.make_current()
        game.hud.set_scoreboard(true)
        await capture(style + "-06-scoreboard")
        game.hud.set_scoreboard(false)
        game.pause_match()
        await capture(style + "-07-paused")
        await click(game.hud._resume_button)
        if game.phase != "running":
            push_error("Resume mouse button did not resume match")
        game.finish_match()
        await capture(style + "-08-finished")
        game.queue_free()
        await settle()
    # 货运中转场（S2d）：机动风格一段，_spawn/对局/观战三张。
    var yard: Node3D = load("res://scenes/tdm/match.tscn").instantiate()
    yard.config = {"style": Styles.MOBILE, "map": "freight", "mode": "tdm", "time_limit": 600, "perks": ["", "", ""]}
    get_tree().root.add_child(yard)
    get_tree().current_scene = yard
    var yard_began := Time.get_ticks_msec()
    while yard.phase == "loading" and Time.get_ticks_msec() - yard_began < 45000:
        await get_tree().process_frame
    if yard.phase != "running":
        push_error("Rendered match did not start: freight")
        get_tree().quit(1)
        return
    await capture("freight-09-spawn")
    yard.overview.make_current()
    await capture("freight-10-arena")
    yard.player.cam.make_current()
    yard.finish_match()
    await capture("freight-11-finished")
    yard.queue_free()
    await settle()

    # 爆破：真实回合 UI、安放交互、双房间破坏与渲染帧耗时。
    var demolition: Node3D = load("res://scenes/tdm/match.tscn").instantiate()
    demolition.config = {"style": Styles.MOBILE, "map": "freight", "mode": "demolition",
        "time_limit": 600, "perks": ["", "", ""]}
    get_tree().root.add_child(demolition)
    get_tree().current_scene = demolition
    var demolition_began := Time.get_ticks_msec()
    while demolition.phase == "loading" and Time.get_ticks_msec() - demolition_began < 45000:
        await get_tree().process_frame
    if demolition.phase != "running":
        push_error("Rendered match did not start: demolition")
        get_tree().quit(1)
        return
    _measuring = true
    frame_ms.clear()
    demolition.rules.tick(demolition.rules.prepare_seconds)
    await capture("demolition-12-spawn")
    var site: Vector3 = demolition.rules.sites["A"]["center"]
    demolition.player.global_position = site
    await settle(3)
    Input.action_press("interact")
    demolition.player._on_interact_pressed()
    await settle(3)
    await capture("demolition-13-plant")
    for frame in 360:
        await get_tree().physics_frame
        if demolition.rules.phase == demolition.rules.PLANTED:
            break
    Input.action_release("interact")
    demolition.player._on_interact_released()
    await capture("demolition-14-planted")
    demolition.overview.make_current()
    await capture("demolition-15-arena")
    demolition.player.cam.make_current()
    demolition.hud.set_scoreboard(true)
    await capture("demolition-16-scoreboard")
    demolition.hud.set_scoreboard(false)
    if demolition.player.is_dead:
        demolition._spawn(0)
    demolition.player.global_position = Vector3(16, 0, 16)
    var frag := Throwable.new()
    frag.kind = "frag"
    frag.fuse_override = 0.45
    frag.instigator = demolition.player
    Effects.root().add_child(frag)
    frag.global_position = Vector3(0, 0.55, 0)
    for frame in 180:
        await get_tree().physics_frame
    demolition.overview.make_current()
    demolition.overview.global_position = Vector3(8, 10, 10)
    demolition.overview.look_at(Vector3(0, 1, 0), Vector3.UP)
    await capture("demolition-17-breach")
    _measuring = false
    var metrics := frame_metrics()
    metrics["video_adapter"] = RenderingServer.get_video_adapter_name()
    metrics["display_server"] = DisplayServer.get_name()
    metrics["window_size"] = get_window().size
    print("DEMOLITION_RENDER_METRICS ", JSON.stringify(metrics))
    demolition.queue_free()
    await settle()
    print("[STYLE-CAPTURE] done")
    get_tree().quit()
