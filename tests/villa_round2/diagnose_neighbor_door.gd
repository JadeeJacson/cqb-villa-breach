extends "res://tests/villa_round2/play_full_mission.gd"
## Real moving door beside an unobstructed path; no world/nav/gameplay rewrites.
func _ready() -> void:
    if not controller: super._ready(); return
    process_mode=Node.PROCESS_MODE_ALWAYS; fixture.call_deferred()
func fixture() -> void:
    scene=Node3D.new();add_child(scene);Effects.level_root=scene
    var floor_body:=StaticBody3D.new();scene.add_child(floor_body)
    var cs:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(20,.2,20);cs.shape=box;cs.position.y=-.1;floor_body.add_child(cs)
    actor=Player.new();scene.add_child(actor)
    for i in 3:await get_tree().physics_frame
    # Path is along x=0. This leaf is entirely to its right, within the driver's
    # broad search radius and 60deg heading cone, but never touches the operator.
    var door:=Door.create(scene,Vector3(1,0,-1),1.4,0)
    door.name="UnrelatedMovingLeaf"
    door.crack_open(actor.eye_position(),false)
    previous=actor.global_position
    check(door.is_busy and not actor.is_on_wall(),"fixture has a real moving leaf without operator contact")
    var before:=actor.global_position
    var selected:bool=await clear_door(Vector3(0,0,-3),false)
    check(not selected,"unrelated busy leaf does not preempt an unobstructed route")
    check(Vector2(actor.global_position.x-before.x,actor.global_position.z-before.z).length()<.001,"operator is not backed away from a neighboring door")
    print("NEIGHBOR_DOOR_DIAGNOSTIC_DONE checks=%d failures=%d"%[checks,failures])
    AudioManager.request_quit(failures)
