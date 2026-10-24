extends Node
const Runtime = preload("res://scripts/world/mall_reset/mall_reset_runtime.gd")
var passed := 0
var failed := 0
func check(ok: bool,label: String) -> void:
    if ok:passed+=1;print("PASS ",label)
    else:failed+=1;push_error("FAIL "+label)
func _ready() -> void:
    var runtime := Runtime.new()
    runtime.spawn_actors = false
    add_child(runtime)
    await runtime.built
    for i in 4:Effects.eject_casing(Vector3(-1+i*.2,1.2,23),Vector3.RIGHT)
    check(alive(runtime)==4,"four real production casings created")
    for i in 75:await get_tree().physics_frame
    var clinked := 0
    var monitoring := 0
    for body in runtime.world.get_children():
        if body is RigidBody3D and body.get_meta("clinked",false):
            clinked+=1
            if not body.contact_monitor:monitoring+=1
    check(monitoring==4,"one-shot raw contact sampling avoids scene-signal contact monitor")
    check(clinked==4,"all four casings contact real mall structure and clink")
    for i in 180:await get_tree().physics_frame
    check(alive(runtime)==0,"casing lifetime removes all live physics bodies")
    print("MALL_CASING_CONTACTS passed=%d failed=%d" % [passed,failed])
    AudioManager.request_quit(0 if failed==0 else 1)

func alive(runtime: Node3D) -> int:
    var total := 0
    for body in runtime.world.get_children():
        if body is RigidBody3D:total+=1
    return total
