extends Node3D
const Builder=preload("res://scripts/world/villa_exterior_builder.gd")
var checks:=0
var failed:=0
func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:failed+=1
    print("  OK   " if ok else "[FAIL] ",label)
func _ready() -> void:
    var s: Dictionary=Builder.create(self)
    check(s.ok,"complete original scene constructs")
    if not s.ok:get_tree().quit(1);return
    var finish: Dictionary=s.get("door_hardware_finish",{})
    check(finish.get("doors",0)==8,"all eight B1 utility doors have rear hardware")
    check(finish.get("new_colliders",-1)==0 and not finish.get("replaces_latch",true),"no new collider, production latch not replaced")
    var count:=0
    for id in s.doors:
        var door: Door=s.doors[id]
        var root:=door._body.get_node_or_null("B1HardwareFinish")
        if not String(id).begins_with("b1."):
            check(root==null,"non-B1 doors unchanged: "+id)
            continue
        count+=1
        check(root!=null,"hardware attached to moving body: "+id)
        if root==null:continue
        check(root.get_child_count()==5,"one rear knob, one rose, three hinge barrels: "+id)
        var rear: MeshInstance3D=root.get_node("RearKnob")
        check(rear.mesh==door._latch.mesh and rear.material_override==door._latch.material_override,"same original knob mesh/material, original latch retained: "+id)
        check(rear.position.is_equal_approx(Vector3(door._width-.1,1.02,-.06)),"rear knob mirrored on actual back face: "+id)
        check(door._latch.position.is_equal_approx(Vector3(door._width-.1,1.02,.06)),"original latch position unchanged: "+id)
        check(door._body.get_child(0) is CollisionShape3D and door._body.collision_layer==4,"original collision child and layer unchanged: "+id)
        check(root.find_children("*","CollisionObject3D",true,false).is_empty() and root.find_children("*","CollisionShape3D",true,false).is_empty(),"purely visual, no hidden physical relaxation: "+id)
        for side in [-1,1]:
            door.restore_to(door.global_position,Door.FULL_ANGLE,side)
            check(rear.get_parent()==root and rear.position.is_equal_approx(Vector3(door._width-.1,1.02,-.06)),"hardware follows actual full-open body: "+id+"/"+str(side))
        door.restore_to(door.global_position,0,1)
    check(count==8 and s.definition.data.rooms.size()==37 and s.doors.size()==30 and s.definition.data.routes.size()==46,"original identities 37/30/46")
    s.root.free();Effects.level_root=null;AudioManager.stop_all()
    await get_tree().process_frame
    print("[DOOR-HARDWARE] checks=%d failed=%d"%[checks,failed])
    get_tree().quit(1 if failed else 0)
