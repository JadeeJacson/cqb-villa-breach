extends SceneTree
const Action=preload("res://scripts/characters/actions/tactical_action.gd")
const Handoff=preload("res://scripts/characters/actions/death_handoff.gd")
var checks:=0
var failures:=0
func expect(value:bool,label:String)->void:
    checks+=1
    if not value:failures+=1;push_error("FAIL "+label)
func _initialize()->void:
    var a=Action.new()
    for cycle in 200:
        expect(a.begin_threshold(-1.0 if cycle%2 else 1.0),"threshold start")
        for frame in 60:a.advance(1.0/120.0)
        expect(not a.active(),"threshold bounded")
    expect(a.serial==200,"action serial")
    expect(a.sample().size()==7,"stable sample schema")
    var sk:=Skeleton3D.new()
    for name:String in Handoff.SEGMENTS:sk.add_bone(name)
    var h=Handoff.new()
    for frame in 600:
        for i in sk.get_bone_count():sk.set_bone_pose_position(i,Vector3(frame*.0001,0,0))
        sk.force_update_all_bone_transforms();expect(h.capture(sk,Vector3(.01,0,0),1.0/60.0),"capture")
    var metrics:Dictionary=h.debug_metrics()
    expect(metrics.captures==600 and metrics.contexts==0,"capture accounting")
    expect(h.previous.size()==16 and h.current.size()==16 and h.velocities.size()==16 and h.angular_velocities.size()==16,"fixed arrays")
    var context:=h.make_context(Vector3.ZERO,Vector3.ZERO,Vector3.FORWARD,0.0,"torso",false,9)
    expect(context.bone_motion.size()==16 and context.bone_angular_motion.size()==16,"context once")
    expect(h.debug_metrics().contexts==1,"single context allocation")
    expect(h.mark_presented(context.handoff_serial),"consume")
    expect(h.make_context(Vector3.ZERO,Vector3.ZERO,Vector3.FORWARD,0.0,"torso",false,10).is_empty(),"duplicate blocked")
    sk.free()
    print("ACTION_RUNTIME_BUDGET %d checks / %d failures" % [checks,failures])
    quit(1 if failures else 0)
