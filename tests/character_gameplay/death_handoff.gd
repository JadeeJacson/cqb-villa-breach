extends SceneTree
const Handoff=preload("res://scripts/characters/actions/death_handoff.gd")
var checks:=0
var failures:=0
func expect(value:bool,label:String)->void:
    checks+=1
    if not value:failures+=1;push_error("FAIL "+label)
func _initialize()->void:
    var sk:=Skeleton3D.new();get_root().add_child(sk)
    for name:String in Handoff.SEGMENTS:sk.add_bone(name)
    var h=Handoff.new()
    expect(not h.capture(sk,Vector3.ZERO,0.0),"reject zero delta")
    expect(h.capture(sk,Vector3(1,0,0),1.0/60.0),"first capture")
    for i in sk.get_bone_count():sk.set_bone_pose_position(i,Vector3(.01,0,0))
    sk.force_update_all_bone_transforms()
    expect(h.capture(sk,Vector3(1,0,0),.01),"second capture")
    expect(h.ready and h.velocities.size()==Handoff.SEGMENTS.size(),"motion ready")
    var bad:=h.make_context(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,1,"torso",false,1)
    expect(bad.is_empty(),"reject direction")
    var context:=h.make_context(Vector3(1,0,0),Vector3(0,1,0),Vector3(0,0,-1),8.0,"torso",false,77)
    expect(not context.is_empty(),"context")
    expect(context.bone_motion.size()==Handoff.SEGMENTS.size(),"all segments")
    expect(context.impact.direction.is_equal_approx(Vector3(0,0,-1)),"normalized impact")
    expect(not h.consumed(),"not consumed early")
    expect(h.mark_presented(context.handoff_serial),"present once")
    expect(h.consumed(),"consumed")
    expect(not h.mark_presented(context.handoff_serial),"no duplicate mark")
    expect(h.make_context(Vector3.ZERO,Vector3.ZERO,Vector3.FORWARD,0,"head",true,2).is_empty(),"no duplicate context")
    h.reset();expect(not h.ready and not h.consumed(),"reset")
    print("DEATH_HANDOFF %d checks / %d failures" % [checks,failures])
    quit(1 if failures else 0)
