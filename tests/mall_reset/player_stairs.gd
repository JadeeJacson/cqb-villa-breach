extends Node
const Runtime = preload("res://scripts/world/mall_reset/mall_reset_runtime.gd")
var passed := 0
var failed := 0
func _ready() -> void:
    var runtime := Runtime.new()
    runtime.spawn_hostiles = false
    add_child(runtime)
    await runtime.built
    if not runtime.nav_ready: AudioManager.request_quit(1);return
    runtime.buddy.process_mode = Node.PROCESS_MODE_DISABLED
    var player: Player = runtime.player
    for stair: Dictionary in runtime.geometry.stairs:
        var r: Array = stair.run
        var x: float = (r[0]+r[1])*.5
        var up_negative: bool = stair.ascend=="-z"
        var low := Vector3(x,stair.y0+.08,r[3]+.7 if up_negative else r[2]-.7)
        var high := Vector3(x,stair.y1+.08,r[2]-.7 if up_negative else r[3]+.7)
        for ascending in [true,false]:
            var a := low if ascending else high
            var b := high if ascending else low
            player.position = a
            player.velocity = Vector3.ZERO
            var yaw := 0.0 if b.z<a.z else PI
            player._yaw = yaw
            player.rotation.y = yaw
            for i in 5: await get_tree().physics_frame
            Input.action_press("move_forward")
            var reached := false
            for i in 280:
                await get_tree().physics_frame
                var delta := b-player.position
                if Vector2(delta.x,delta.z).length()<.55 and absf(delta.y)<.3:
                    reached = true
                    break
            Input.action_release("move_forward")
            print("STAIR ",stair.id," ascending=",ascending," reached=",reached," at=",player.position," goal=",b)
            if reached:passed+=1
            else:failed+=1;push_error("Actual Player failed "+stair.id)
    print("MALL_PLAYER_STAIRS passed=%d failed=%d" % [passed,failed])
    AudioManager.request_quit(0 if failed==0 else 1)
