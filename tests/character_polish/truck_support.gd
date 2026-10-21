extends Node3D
const Truck=preload("res://scripts/world/getaway_truck.gd")
func _ready() -> void:run.call_deferred()
func run() -> void:
    var floor_body:=StaticBody3D.new();floor_body.collision_layer=1
    var cs:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(20,.2,20);cs.shape=box
    floor_body.add_child(cs);add_child(floor_body);floor_body.position.y=-.1
    var truck:=Truck.new();truck.position=Vector3(0,.5,0);add_child(truck)
    for i in 240:await get_tree().physics_frame
    var supported:=truck.global_position.y>-.05 and truck.global_position.y<1.0
    var shaped:=false
    for child in truck.get_children():
        if child is CollisionShape3D and child.shape!=null and not child.disabled:shaped=true
    print("[TRUCK-SUPPORT] checks=2 failed=%d y=%f collider=%s"%[int(not supported)+int(not shaped),truck.global_position.y,shaped])
    truck.free();AudioManager.request_quit(int(not supported)+int(not shaped))
