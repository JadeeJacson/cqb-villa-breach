extends Node
## Real death events + pause/menu/restart integration, isolated and explicit.
var checks := 0
var failures: Array[String] = []
func check(ok: bool,label: String) -> void:
    checks += 1
    if not ok:
        failures.append(label)
        push_error("DEPOT_FLOW "+label)

func run(host) -> void:
    for group in ["enemies","buddies"]:
        for actor in get_tree().get_nodes_in_group(group):
            actor.set_physics_process(false)
    var phase := int(Engine.get_meta("depot_flow_phase",0))
    if phase==0:
        var pause_event := InputEventAction.new()
        pause_event.action = "ui_cancel"
        pause_event.pressed = true
        host._unhandled_input(pause_event)
        var elapsed: float = host.gm.elapsed
        check(get_tree().paused and host.pause_menu.visible,"pause opens and stops tree")
        await get_tree().create_timer(1.2,true,false,true).timeout
        check(is_equal_approx(elapsed,host.gm.elapsed),"pause freezes mission timer")
        host.pause_menu.resume_requested.emit()
        check(not get_tree().paused and not host.pause_menu.visible,"resume restores world")
        await get_tree().process_frame
        check(host.hud._timer.text==GameManager.fmt_time(host.gm.elapsed),"HUD clock excludes paused wall time")
    var results: Array = []
    EventBus.run_finished.connect(func(result: Dictionary) -> void: results.append(result))
    if phase==0:
        host.player.damage(1000,Vector3.ZERO)
    else:
        get_tree().get_nodes_in_group("hostages")[0].take_damage(1000,false,Vector3.ZERO)
    var start := Time.get_ticks_msec()
    while results.is_empty() and Time.get_ticks_msec()-start<15000:
        await get_tree().process_frame
    check(results.size()==1,"one failure result phase "+str(phase))
    if not results.is_empty():
        check(not results[0].won and results[0].rank=="F","failure never wins phase "+str(phase))
        check(results[0].reason==("player_died" if phase==0 else "hostage_died"),"specific failure reason phase "+str(phase))
        check(get_tree().paused and host.results.visible,"failure shows interactive frozen results")
    if phase==0 and failures.is_empty():
        Engine.set_meta("depot_flow_phase",1)
        Engine.set_meta("depot_flow_checks",checks)
        host.results.restart_requested.emit()
        return
    checks += int(Engine.get_meta("depot_flow_checks",0))
    if phase==1:
        check(host.player.hp>0 and host.gm.enemy_total==12,"restart creates fresh mission/player")
        host.results.menu_requested.emit()
        check(get_tree().paused and not host.results.visible and not host.hud.visible,"menu hides gameplay and debrief")
    print("DEPOT_FLOW_CONTRACT checks=",checks," failures=",failures.size())
    print(JSON.stringify({"checks":checks,"failures":failures,"scope":"Original damage/death events, pause, resume, same-seed restart, menu."}))
    get_tree().quit(0 if failures.is_empty() else 2)
