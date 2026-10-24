extends Node
## Automated integration contract. Scripted actor actions, NOT a human combat run.
const Rules = preload("res://scripts/world/depot_reset/mission_rules.gd")
var checks := 0
var failures: Array[String] = []

func check(ok: bool,label: String) -> void:
    checks += 1
    if not ok:
        failures.append(label)
        push_error("DEPOT_CONTRACT "+label)

func run(host) -> void:
    # Freeze hostile perception only for this explicit test; no runtime behavior fork.
    for enemy in get_tree().get_nodes_in_group("enemies"):
        enemy.set_physics_process(false)
    for buddy in get_tree().get_nodes_in_group("buddies"):
        buddy.set_physics_process(false)
    host.player.set_physics_process(false)
    host.director.set_process(false)
    for mask in range(16):
        check(Rules.complete(12 if mask&1 else 11,12,2 if mask&2 else 1,2,3 if mask&4 else 2,3,bool(mask&8))==(mask==15),"joint objective mask "+str(mask))
    check(not Rules.complete(0,0,2,2,3,3,true),"empty enemies fail closed")
    check(not Rules.complete(12,12,0,0,3,3,true),"missing civilian spawn fail closed")
    check(Rules.grade(false,1,.9,0,12,12,0)=="F","loss rank")
    check(Rules.grade(true,200,.9,0,12,12,1)=="B","ROE caps top ranks")
    check(Rules.grade(true,200,.9,0,0,12,0)=="B","no custody caps top ranks")
    check(Rules.grade(true,200,.9,0,12,12,0)=="S","clean rank")
    check(not host.director.is_complete(),"spawn not complete")
    for item in get_tree().get_nodes_in_group("evidence"):
        item.take()
    check(host.gm.evidence_taken==3,"real evidence collection")
    for enemy in get_tree().get_nodes_in_group("enemies"):
        enemy._surrender()
        enemy.arrest()
        # Original manager must ignore repeat arrest events.
        EventBus.enemy_arrested.emit(enemy)
    check(host.gm._handled.size()==host.total and host.gm.arrests==host.total,"real custody and duplicate event idempotence")
    for door in get_tree().get_nodes_in_group("doors"):
        if door.locked:
            door.ai_open(Vector3(11.6,0,-5))
            check(door.locked,"civilian AI cannot bypass records lock")
            for attempt in range(6):
                if not door.locked:
                    break
                door.kick(Vector3(11.6,0,-5))
                await get_tree().create_timer(.15).timeout
            check(not door.locked,"original repeated kicks breach records lock")
    var civilians := get_tree().get_nodes_in_group("hostages")
    for civilian in civilians:
        civilian.rescue()
    check(host.gm.hostage_rescued==2 and host.director.evacuated==0,"release is not evacuation")
    host.player.position = Vector3(-18,.06,21)
    check(not host.director.is_complete(),"release plus player exfil cannot win")
    # Real escort: civilians move under original physics/nav, never teleport them.
    # Guide avatar follows each civilian at 3m; this tests escort AI, not player input.
    for civilian in civilians:
        print("DEPOT_ESCORT_BEGIN ",civilian.name)
        var start := Time.get_ticks_msec()
        while not civilian.evacuated and Time.get_ticks_msec()-start<100000:
            host.player.position = civilian.position+Vector3(0,0,3)
            await get_tree().physics_frame
        print("DEPOT_ESCORT_END ",civilian.name," arrived=",civilian.evacuated," pos=",civilian.position," pushes=",civilian.door_pushes)
        check(civilian.evacuated,"physical civilian escort "+civilian.name)
        if not civilian.evacuated:
            print("DEPOT_ESCORT_STUCK ",civilian.name," pos=",civilian.position," pushes=",civilian.door_pushes)
    check(host.director.evacuated==2,"two real arrivals")
    if host.director.evacuated==2:
        EventBus.hostage_evacuated.emit(civilians[0])
        check(host.director.evacuated==2,"duplicate arrival ignored")
    host.player.position = Vector3(-13,.06,21)
    check(not host.director.is_complete(),"all work without player extraction cannot win")
    host.player.position = Vector3(-18,.06,21)
    check(host.director.is_complete(),"complete after actual escort and player extraction")
    var captured: Array = []
    EventBus.run_finished.connect(func(result: Dictionary) -> void: captured.append(result))
    host.director.set_process(true)
    var wait_start := Time.get_ticks_msec()
    while captured.is_empty() and Time.get_ticks_msec()-wait_start<15000:
        await get_tree().process_frame
    check(captured.size()==1,"one original manager result")
    if not captured.is_empty():
        check(bool(captured[0].won) and captured[0].evidence_taken==3 and captured[0].hostage_rescued==2,"result preserves stats")
        check(host.get_tree().paused and host.results.visible,"result freezes gameplay with live UI")
    print("DEPOT_MISSION_CONTRACT checks=",checks," failures=",failures.size())
    print(JSON.stringify({"checks":checks,"failures":failures,"scope":"Scripted integration and original civilian physics/nav escort, not manual combat acceptance."}))
    host.get_tree().quit(0 if failures.is_empty() else 2)
