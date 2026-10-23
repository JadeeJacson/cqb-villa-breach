extends Node
const Runtime = preload("res://scripts/world/mall_reset/mall_reset_runtime.gd")
var passed := 0
var failed := 0
func _ready() -> void:
    var runtime := Runtime.new()
    runtime.spawn_hostiles = false
    add_child(runtime)
    await runtime.built
    if not runtime.nav_ready:AudioManager.request_quit(1);return
    var player: Player = runtime.player
    var buddy: Buddy = runtime.buddy
    player.set_physics_process(false)
    player.set_process(false)
    for stair: Dictionary in runtime.geometry.stairs:
        var r: Array = stair.run
        var x: float = (r[0]+r[1])*.5
        var negative: bool = stair.ascend=="-z"
        var low := Vector3(x,stair.y0+.08,r[3]+.7 if negative else r[2]-.7)
        var high := Vector3(x,stair.y1+.08,r[2]-.7 if negative else r[3]+.7)
        for up in [true,false]:
            buddy.set_order(Buddy.Order.HOLD)
            buddy.position = low if up else high
            buddy.velocity = Vector3.ZERO
            player.position = (high if up else low)+Vector3(0,0,(-4.5 if negative else 4.5)*(1.0 if up else -1.0))
            player.rotation = Vector3.ZERO
            for i in 4:await get_tree().physics_frame
            buddy.set_order(Buddy.Order.FOLLOW)
            var reached := false
            for i in 900:
                await get_tree().physics_frame
                if absf(buddy.position.y-player.position.y)<.16 and buddy.position.distance_to(player.position)<4.0:
                    reached = true
                    break
            print("BUDDY_STAIR ",stair.id," up=",up," reached=",reached," at=",buddy.position," player=",player.position)
            if reached:passed+=1
            else:failed+=1;push_error("Buddy stair traversal failed "+stair.id)
    print("MALL_BUDDY_STAIRS passed=%d failed=%d" % [passed,failed])
    AudioManager.request_quit(0 if failed==0 else 1)
