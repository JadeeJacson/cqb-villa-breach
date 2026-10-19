extends Node3D
func _ready() -> void:
    _run.call_deferred()
func _run() -> void:
    for cycle in 12:
        for key in ["step_wood","step_concrete","step_stone","step_metal","step_grass","step_glass","step_fabric"]:
            AudioManager.play_2d(key)
            AudioManager.play_3d(key,Vector3.ZERO)
            await get_tree().process_frame
        AudioManager.start_ambient()
        AudioManager.stop_all()
        await get_tree().process_frame
    var drained: bool = await AudioManager.drain_playbacks()
    print("[QUICK-AUDIO-EXIT] cycles=12 drained=",drained," pending=",AudioManager.pending_playback_count())
    if not drained:get_tree().quit(1);return
    get_tree().quit()
