extends Node3D
var checks:=0
var failed:=0
func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:failed+=1
    print("  OK   " if ok else "[FAIL] ",label)
func _ready() -> void:_run.call_deferred()
func _run() -> void:
    var original: AudioStreamWAV=AudioManager.stream_for("step_wood",0)
    AudioManager.play_2d("step_wood")
    AudioManager.start_ambient()
    var wind: AudioStreamPlayer=AudioManager._wind_player
    AudioManager.play_3d("step_wood",Vector3.ZERO)
    var players:=get_tree().get_nodes_in_group("sfx_players")
    check(players.size()==1,"real scene-owned 3D transient created")
    AudioManager.stop_all(false)
    check(wind.playing,"transient-only cleanup preserves ambient")
    check(AudioManager._ui_player.stream!=null,"transient-only cleanup preserves UI stream")
    for player in players:
        check(player.is_queued_for_deletion(),"stopped one-shot cannot depend on finished to free")
        check(player.stream==null,"3D stream detached synchronously before deferred deletion")
    AudioManager.stop_all()
    check(AudioManager._ui_player.stream==null,"full cleanup detaches UI stream")
    check(wind.stream==null and not wind.playing,"ambient playback stopped and stream detached before deletion")
    check(AudioManager._wind_player==null,"full cleanup clears ambient owner for restart")
    await get_tree().process_frame
    check(get_tree().get_nodes_in_group("sfx_players").is_empty(),"all transient nodes freed after deferred deletion")
    check(AudioManager.stream_for("step_wood",0)==original,"cleanup retains reusable synthesis cache")
    AudioManager.start_ambient()
    var again: AudioStreamPlayer=AudioManager._wind_player
    check(again!=null and again.playing,"ambient can restart after full cleanup")
    AudioManager.stop_ambient()
    check(not again.playing and again.stream==null,"stop_ambient releases active playback immediately")
    AudioManager.play_2d("step_wood")
    check(AudioManager._ui_player.playing,"UI can replay after cleanup")
    AudioManager.stop_all()
    await get_tree().process_frame
    check(AudioManager.stop_all()==0,"cleanup idempotent")
    # A deliberately held external reference MUST make the drain report timeout,
    # proving this is observed retirement rather than a fixed sleep / muted audio.
    AudioManager.play_2d("step_wood")
    var held: AudioStreamPlayback = AudioManager._ui_player.get_stream_playback()
    check(not await AudioManager.drain_playbacks(5),"negative control: live external playback ref prevents false drained result")
    held = null
    check(await AudioManager.drain_playbacks(),"retirement completes after external ref released")
    check(AudioManager.pending_playback_count()==0,"no tracked native playback survives drain")
    get_tree().paused=true
    check(await AudioManager.drain_playbacks(),"paused scene still drains through ALWAYS autoload")
    get_tree().paused=false
    print("[AUDIO-CLEANUP] checks=%d failed=%d"%[checks,failed])
    get_tree().quit(1 if failed else 0)
