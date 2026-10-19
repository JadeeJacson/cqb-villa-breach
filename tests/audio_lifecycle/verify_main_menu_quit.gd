extends Node3D
func _ready() -> void:_run.call_deferred()
func _run() -> void:
    GameState.auto_start=false
    GameState.mission=0
    var main: Node3D=load("res://scenes/main.tscn").instantiate()
    add_child(main)
    for tick in 600:
        if main.level_ready:break
        await get_tree().physics_frame
    if not main.level_ready or main.menu==null:
        push_error("Production main/menu did not initialize")
        AudioManager.request_quit(1)
        return
    AudioManager.play_2d("ui_click")
    AudioManager.start_ambient()
    AudioManager.drain_finished.connect(func(ok: bool) -> void:
        print("[MAIN-MENU-QUIT] initialized=true drained=",ok," pending=",AudioManager.pending_playback_count())
    )
    main.menu.quit_requested.emit()
