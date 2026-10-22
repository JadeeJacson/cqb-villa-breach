extends "res://tests/villa_round2/play_full_mission.gd"
## Diagnostic fixture only: operator placement/AI removal are explicit fixture setup.
## NOT a full mission pass. Movement/doors after setup use the unchanged real driver.
func _ready() -> void:
    if not controller: super._ready(); return
    process_mode = Node.PROCESS_MODE_ALWAYS
    fixture.call_deferred()
func visible_enemy() -> Enemy: return null
func fixture() -> void:
    GameState.mission=0;GameState.op=0;GameState.difficulty=0;GameState.with_buddy=false
    GameState.daily_mode=false;GameState.auto_start=true;GameState.pending_seed=20261019
    get_tree().change_scene_to_file("res://scenes/main.tscn")
    if not await wait_scene(): check(false,"diagnostic fixture ready"); AudioManager.request_quit(1); return
    for group in ["enemies","buddies","hostages"]:
        for node in get_tree().get_nodes_in_group(group): node.queue_free()
    for i in 3: await get_tree().physics_frame
    var door: Door
    for node in get_tree().get_nodes_in_group("doors"):
        if node.name == "b1_p_outside_utility": door=node
    for opened in [false,true]:
        actor.global_position=Vector3(-10.24648,-2.477344,-11.12748)
        actor.velocity=Vector3.ZERO
        if opened: door.ai_open(door.get_meta("ai_open_from",actor.global_position))
        else: door.ai_close()
        for i in 60: await get_tree().physics_frame
        previous=actor.global_position;frames=0
        print("[STAIR-FIXTURE] open=",opened," start=",actor.global_position," portal=",door.opening_center()," leaf=",door.open_frac)
        check(await move_to(Vector3(-7.8,-3.2,-3.4),.2),"isolated external staircase path open="+str(opened))
    print("STAIR_ROUTE_DIAGNOSTIC_DONE checks=%d failures=%d"%[checks,failures])
    AudioManager.request_quit(failures)
