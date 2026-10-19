extends Node3D
signal quit_requested
var mode: String
func _ready() -> void:_run.call_deferred()
func _run() -> void:
    mode=OS.get_environment("AUDIO_QUIT_MODE")
    if mode.is_empty():mode="menu"
    AudioManager.play_2d("step_wood")
    AudioManager.play_3d("step_metal",Vector3.ZERO)
    AudioManager.start_ambient()
    await get_tree().physics_frame
    AudioManager.drain_finished.connect(func(ok: bool) -> void:
        print("[AUDIO-QUIT] mode=",mode," drained=",ok," pending=",AudioManager.pending_playback_count())
    )
    if mode=="window":
        get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
    elif mode=="paused":
        get_tree().paused=true
        AudioManager.request_quit()
    elif mode=="exit-code":
        AudioManager.request_quit(7)
    else:
        # Same Signal->Callable wiring as production menu, not a call to quit().
        quit_requested.connect(AudioManager.request_quit)
        quit_requested.emit()
