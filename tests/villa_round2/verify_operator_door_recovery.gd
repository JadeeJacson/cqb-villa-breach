extends Node
## Fixed full-world counterexample; spawn coordinates are explicit fixture setup,
## not a claim of full-route completion. All recovery uses actual input/physics.
class ManualOperator:
    extends "res://tests/villa_round2/play_full_mission.gd"
    func _ready()->void:pass
var controller:=false
var checks:=0
var failures:=0
func expect(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures+=1
    print("OPERATOR-DOOR-OK " if ok else "OPERATOR-DOOR-FAIL ",label)
func _ready()->void:
    if not controller:
        var driver=get_script().new();driver.controller=true
        get_tree().root.add_child.call_deferred(driver);return
    run.call_deferred()
func run()->void:
    process_mode=Node.PROCESS_MODE_ALWAYS
    GameState.mission=0;GameState.op=0;GameState.difficulty=0;GameState.with_buddy=true
    GameState.daily_mode=false;GameState.auto_start=true;GameState.pending_seed=20261019
    var op:=ManualOperator.new();get_tree().root.add_child(op)
    get_tree().change_scene_to_file("res://scenes/main.tscn")
    expect(await op.wait_scene(),"actual main loaded")
    if op.actor==null:AudioManager.request_quit(1);return
    for node in get_tree().get_nodes_in_group("enemies")+get_tree().get_nodes_in_group("buddies"):
        node.set_physics_process(false);node.set_process(false)
    var door:Door
    for candidate:Door in get_tree().get_nodes_in_group("doors"):
        if String(candidate.name)=="b1_p_outside_utility":door=candidate
    expect(door!=null,"actual basement utility door found")
    if door==null:AudioManager.request_quit(1);return
    # Establish the real fully-open inner leaf while Player is outside sweep.
    op.actor.velocity=Vector3.ZERO
    op.previous=op.actor.global_position
    door.crack_open(Vector3(-10,-3.199,-13.1))
    for frame in 90:await op.tick()
    expect(door.is_cracked() and not door.is_busy,"actual door setup reached cracked pose")
    print("OPERATOR-DOOR-FIXTURE dir=",door._dir," angle=",door.open_frac," pos=",door.global_position)
    op.actor.global_position=Vector3(-8.975475,-3.199059,-12.74088);op.actor.velocity=Vector3.ZERO
    op.previous=op.actor.global_position
    door.close_door()
    for frame in 30:await op.tick()
    op.look(op.actor.eye_position()+Vector3.RIGHT)
    Input.action_press("move_forward")
    for frame in 20:await op.tick()
    op.stop()
    expect(door.is_busy and op.actor.is_on_wall(),"actual anti-pinch pending close plus motor wall contact established")
    var touched:=false
    for index in op.actor.get_slide_collision_count():
        var hit:=op.actor.get_slide_collision(index)
        touched=touched or (hit.get_collider().has_meta("door") and hit.get_collider().get_meta("door")==door)
        print("OPERATOR-DOOR-CONTACT ",hit.get_collider().get_path()," point=",hit.get_position()," meta=",hit.get_collider().has_meta("door"))
    expect(touched,"actual slide collision belongs to the pending leaf")
    print("OPERATOR-DOOR-POS ",op.actor.global_position," opening=",door.opening_center())
    var initial:=op.actor.global_position;var initial_angle:=door.open_frac
    op.stop();op.max_step=0.0;op.previous=op.actor.global_position
    var handled:=await op.clear_door(Vector3(-8.24,-3.065,-12.749))
    var moved:=op.actor.global_position.distance_to(initial)
    print("OPERATOR-DOOR-RESULT handled=",handled," moved=",moved," angle_before=",initial_angle," angle_after=",door.open_frac," mode=",door.mode)
    expect(handled,"contact door recognized")
    expect(moved>.1 or door.open_frac<initial_angle-.05,"bounded recovery makes movement or door progress")
    expect(not door.is_busy and door.is_closed(),"actual anti-pinch close completes after recovery")
    expect(op.max_step<.18,"recovery motor has no horizontal teleport")
    op.stop();op.queue_free();op.scene.queue_free()
    for frame in 3:await get_tree().process_frame
    print("OPERATOR_DOOR_DONE checks=%d failures=%d"%[checks,failures]);AudioManager.request_quit(0 if failures==0 else 1)
