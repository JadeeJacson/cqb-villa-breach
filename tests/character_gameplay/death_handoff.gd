extends SceneTree
const Handoff=preload("res://scripts/characters/actions/death_handoff.gd")
var checks:=0
var failures:=0
func expect(value:bool,label:String)->void:
    checks+=1
    if not value:failures+=1;push_error("FAIL "+label)
func _initialize()->void:call_deferred("run")
func run()->void:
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
    # The profile is the physics part->bone authority. Matching only the
    # number of cached bones hid a missing abdomen (spine03) behind root fallback.
    var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/characters/ragdoll_v2.json"))
    var physical_names: Array[String] = []
    var physical_sk := Skeleton3D.new(); get_root().add_child(physical_sk)
    for row: Dictionary in profile.segments:
        physical_names.append(String(row.bone)); physical_sk.add_bone(String(row.bone))
    var coverage := Handoff.SEGMENTS.size() == physical_names.size()
    for name: String in physical_names: coverage = coverage and name in Handoff.SEGMENTS
    expect(coverage,"capture set exactly covers every configured physics bone")
    await process_frame # Native Skeleton caches must be initialized before sampling.
    var bridge := Handoff.new()
    var first: bool = bridge.capture(physical_sk,Vector3.ZERO,.01)
    expect(first,"physics-only skeleton supports initial capture")
    physical_sk.set_bone_pose_position(physical_sk.find_bone("spine03"),Vector3(.02,0,0))
    physical_sk.force_update_all_bone_transforms()
    await process_frame
    var second: bool = bridge.capture(physical_sk,Vector3.ZERO,.01)
    expect(second and bridge.ready,"physics-only skeleton supports motion capture")
    var physical_context: Dictionary = bridge.make_context(Vector3.ZERO,Vector3.UP,Vector3.FORWARD,2.4,"torso",false,99)
    var abdomen: Vector3 = physical_context.get("bone_motion",{}).get("spine03",Vector3.ZERO)
    expect(abdomen.is_equal_approx(Vector3(2,0,0)),"abdomen keeps its sampled motion instead of root fallback")
    print("DEATH_HANDOFF %d checks / %d failures" % [checks,failures])
    quit(1 if failures else 0)
