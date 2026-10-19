extends Node
## Synthetic objective/death events test scene-flow wiring, NOT real mission play.
const PATH="res://scripts/dev/villa_round2_runtime.gd"
var controller:=false
var checks:=0
var failures:=0
func _ready() -> void:
    if not controller:
        var driver: Node=get_script().new()
        driver.controller=true
        get_tree().root.add_child.call_deferred(driver)
        return
    process_mode=Node.PROCESS_MODE_ALWAYS
    _run.call_deferred()
func check(value: bool,message: String) -> void:
    checks+=1
    if not value:
        failures+=1
        printerr("[R2-FLOW-FAIL] ",message)
func wait_ready(path: String, field: String) -> Node:
    var deadline:=Time.get_ticks_msec()+45000
    while Time.get_ticks_msec()<deadline:
        var scene:=get_tree().current_scene
        if is_instance_valid(scene) and scene.get_script()!=null and scene.get_script().resource_path==path and scene.get(field)==true:
            return scene
        await get_tree().physics_frame
    return null
func _run() -> void:
    var before_mission:=GameState.mission
    var before_op:=GameState.op
    check(get_tree().change_scene_to_file("res://scenes/dev/villa_round2_runtime.tscn")==OK,"open independent runtime")
    var scene: Node=await wait_ready(PATH,"ready_for_play")
    check(scene!=null,"initial runtime ready")
    for cycle in 3:
        if scene==null:break
        var old_id:=scene.get_instance_id()
        check(get_tree().get_nodes_in_group("player").size()==1 and get_tree().get_nodes_in_group("enemies").size()==3,"single fresh actor set")
        if cycle==0:
            for enemy in scene.enemies:EventBus.enemy_arrested.emit(enemy)
            scene.ledger.take()
            for frame in 3:await get_tree().physics_frame
            check(scene.finished and scene.won,"synthetic objective events reach success UI")
        else:
            EventBus.player_died.emit()
            check(scene.finished and not scene.won,"death event reaches failure UI")
        check(scene.controls.visible,"result exposes actions")
        scene.controls.get_child(1).pressed.emit()
        scene=await wait_ready(PATH,"ready_for_play")
        check(scene!=null and scene.get_instance_id()!=old_id,"retry button loads fresh scene")
        check(not is_instance_id_valid(old_id),"old scene actually freed")
    if scene!=null:
        var event:=InputEventAction.new()
        event.action="ui_cancel"
        event.pressed=true
        scene._unhandled_input(event)
        check(get_tree().paused,"menu transition begins paused")
        scene.controls.get_child(2).pressed.emit()
        var menu: Node=await wait_ready("res://scripts/main.gd","level_ready")
        check(menu!=null,"back button returns to formal menu")
        check(not get_tree().paused,"menu is not left paused")
        check(GameState.mission==before_mission and GameState.op==before_op,"original mission selection restored")
    print("[R2-FLOW-DONE] checks=%d failures=%d"%[checks,failures])
    AudioManager.request_quit(0 if failures==0 else 1)
