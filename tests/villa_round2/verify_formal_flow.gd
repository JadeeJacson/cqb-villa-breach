extends "res://tests/villa_round2/verify_full_mission.gd"
## Failure injection uses the real Player damage entry, not synthetic result events.
## This is UI/lifecycle testing, not a fourth successful combat mission.
func _run() -> void:
    GameState.mission=0;GameState.op=0;GameState.difficulty=0
    GameState.auto_start=true;GameState.with_buddy=true;GameState.pending_seed=20261019
    get_tree().change_scene_to_file("res://scenes/main.tscn")
    var scene:=await ready_scene()
    check(scene!=null,"formal active mission ready")
    if scene==null:AudioManager.request_quit(1);return
    scene.player.damage(1000.0,scene.player.position+Vector3.FORWARD)
    var finished: Dictionary={}
    EventBus.run_finished.connect(func(value: Dictionary):finished.merge(value))
    var deadline:=Time.get_ticks_msec()+30000
    while Time.get_ticks_msec()<deadline:
        if scene.mode==scene.Mode.OVER and scene.results._root.visible:break
        await get_tree().physics_frame
    check(scene.player.is_dead and scene.results._root.visible and finished.get("won",true)==false,"production damage reaches actual failure results")
    check(scene.mode==scene.Mode.OVER,"failure stops running mode")
    var previous:=scene.get_instance_id()
    scene.results.restart_requested.emit()
    await get_tree().process_frame
    scene=await ready_scene()
    check(scene!=null and scene.get_instance_id()!=previous,"failure retry creates a fresh scene")
    check(scene.player!=null and not scene.player.is_dead and scene.gm._handled.is_empty(),"retry restores a fresh live mission without stale handled actors")
    check(get_tree().get_nodes_in_group("enemies").size()==9,"retry has exactly one enemy set")
    var event:=InputEventAction.new();event.action="ui_cancel";event.pressed=true
    scene._unhandled_input(event)
    check(get_tree().paused and scene.pause_menu.visible,"actual pause before menu exit")
    previous=scene.get_instance_id()
    scene.pause_menu.menu_requested.emit()
    await get_tree().process_frame
    scene=await ready_scene()
    check(scene!=null and scene.get_instance_id()!=previous and not get_tree().paused,"menu exit clears pause and reloads scene")
    check(scene.mode==scene.Mode.MENU and scene.menu.visible,"actual menu restored")
    scene.menu.start_requested.emit(false)
    check(scene.mode==scene.Mode.RUNNING and scene.player!=null and not scene.player.is_dead,"menu starts another actual mission")
    check(get_tree().get_nodes_in_group("buddies").size()==1,"no duplicate Buddy after retry/menu/reentry")
    scene.queue_free()
    for frame in 3:await get_tree().process_frame
    check(get_tree().get_nodes_in_group("enemies").is_empty() and get_tree().get_nodes_in_group("buddies").is_empty(),"lifecycle teardown frees all actors")
    print("[FORMAL-FLOW-DONE] checks=%d failures=%d"%[checks,failures])
    AudioManager.request_quit(0 if failures==0 else 1)
