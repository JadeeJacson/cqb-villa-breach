extends Node
const Runtime = preload("res://scripts/world/mall_reset/mall_reset_runtime.gd")
var passed := 0
var failed := 0
func check(ok: bool, label: String) -> void:
    if ok: passed+=1;print("PASS ",label)
    else: failed+=1;push_error("FAIL "+label)
func _ready() -> void:
    var runtime := Runtime.new()
    runtime.spawn_hostiles = false
    add_child(runtime)
    await runtime.built
    check(runtime.nav_ready,"actors spawn after nav readiness")
    if not runtime.nav_ready:AudioManager.request_quit(1);return
    var player: Player = runtime.player
    var buddy: Buddy = runtime.buddy
    buddy.set_order(Buddy.Order.HOLD)
    check(player.get_script()==Player,"production Player script")
    check(buddy.get_script()==Buddy,"production Buddy script")
    check(buddy._rig.actor.movement_ready,"production skinned Buddy animation loaded")
    for i in 20:await get_tree().physics_frame
    var start := player.position
    Input.action_press("move_forward")
    for i in 80:await get_tree().physics_frame
    Input.action_release("move_forward")
    check(player.position.z<start.z-3.8,"actual WASD Player moves from plaza into south entrance")
    check(player.position.y>-.2 and player.position.y<.3,"Player remains on 1F floor")
    player.set_physics_process(false)
    # Real follower, not a substitute capsule or direct velocity injection.
    player.position = Vector3(-3,0.08,15)
    buddy.position = Vector3(2,0.08,22)
    buddy.velocity = Vector3.ZERO
    buddy.set_order(Buddy.Order.FOLLOW)
    var initial := buddy.position.distance_to(player.position)
    for i in 360:await get_tree().physics_frame
    var final := buddy.position.distance_to(player.position)
    print("BUDDY_DISTANCE before=",initial," after=",final," at=",buddy.position)
    check(final<initial-3.0 and final<4.0,"real Buddy follows through entrance via baked navigation")
    buddy.set_order(Buddy.Order.HOLD)
    # Reproduce sustained obstruction without depending on avoidance thread timing.
    buddy.set_physics_process(false)
    buddy._nav.target_position = Vector3(-3,0,10)
    for i in 4:await get_tree().physics_frame
    buddy._avoid_stall = 1.0
    buddy._avoid_give = 0.0
    buddy.velocity = Vector3.ZERO
    buddy._move_nav(2.0,1.0/60)
    check(buddy._avoid_give>0 and buddy._rig.tactical.mode=="yield","stalled path triggers a visible sidestep")
    var serial: int = buddy._rig.tactical.serial
    buddy.velocity = Vector3.ZERO
    buddy._move_nav(2.0,1.0/60)
    check(buddy._rig.tactical.serial==serial,"consecutive blocked frames do not restart the action")
    buddy.set_physics_process(true)
    # Production physics crossing a dressed shop threshold with actual open Door.
    var door: Door = runtime.doors["1f.p.south_w.service_w"]
    door.swing_open(Vector3(-23,0,14))
    for i in 90:await get_tree().physics_frame
    check(not door.is_closed(),"real room service door opens")
    # Collect through actual Evidence.take event, not direct objective counter writes.
    check(runtime.collected==0,"mission starts with no evidence")
    runtime.evidence[0].take()
    check(runtime.collected==1,"first Evidence.take reaches mission controller")
    runtime.evidence[1].take()
    check(runtime.collected==2,"second Evidence.take reaches mission controller")
    player.position=runtime.anchor("mall.a.exit")
    for i in 2:await get_tree().process_frame
    check(runtime.mission_over and runtime.mission_won,"collection and physical exit completes mission")
    print("MALL_ACTORS passed=%d failed=%d" % [passed,failed])
    AudioManager.request_quit(0 if failed==0 else 1)
