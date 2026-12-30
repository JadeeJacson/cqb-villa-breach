extends Node3D
const Jump=preload("res://scripts/characters/actions/jump_motion.gd")
const Solver := preload("res://scripts/characters/hold/pose_solver.gd")
const BODY := "res://assets/characters/v2/parts/09_Equipment_BoneBound__Pants_Charcoal.gltf"
const IDLE := "res://assets/characters/hold/ready_idle.tres"
var checks:=0
var failed:=0
func ok(value:bool,label:String)->void:
    checks+=1
    if not value:failed+=1;print("JUMP_FAIL ",label)
func _ready()->void:
    var j=Jump.new()
    j.advance(.016,false,-4.0)
    ok(not j.active(),"spawn in air does not invent a jump")
    j.advance(.016,true,0.0)
    j.advance(.016,false,5.0)
    ok(j.phase=="takeoff" and j.launches==1,"observed ground to ascent launches once")
    for frame in 8:j.advance(1.0/60.0,false,4.0-frame*.3)
    ok(j.phase=="airborne" and j.launches==1,"flight not repeated launch")
    j.advance(.016,false,-3.0)
    ok(j.phase=="airborne" and j.landings==0,"descent is not landing")
    j.advance(.016,true,0.0)
    ok(j.phase=="landing" and j.landings==1,"actual ground triggers landing")
    for frame in 15:j.advance(1.0/60.0,true,0.0)
    ok(j.phase=="grounded" and j.landings==1,"bounded recovery")
    j.advance(.016,false,-1.0)
    ok(j.phase=="airborne" and j.launches==1,"walk off edge is fall, not takeoff")
    for bad in [NAN,INF,-1.0,0.0]:
        var previous:float=j.clock;j.advance(bad,false,-1.0)
        ok(j.clock==previous,"invalid delta ignored "+str(bad))
    var previous:float=j.clock;j.advance(.016,false,NAN)
    ok(j.clock==previous,"nonfinite velocity ignored")
    j.advance(.016,true,0.0)
    j.advance(.016,false,-2.0)
    ok(j.phase=="airborne","loss of support during landing returns to air")
    j.advance(.016,false,3.0,true)
    ok(not j.active(),"protected downed restraint pickup cancels")
    j.advance(.016,false,3.0)
    ok(not j.active(),"protected cancellation cannot relaunch in air")
    j.advance(.016,true,0.0);j.advance(.016,false,5.0)
    j.cancel()
    ok(not j.active() and j.clock==0.0,"explicit death cancel")
    j.advance(.016,true,0.0);j.advance(.016,false,5.0);j.advance(20.0,false,2.0)
    ok(j.clock<=.100001,"large step bounded")
    _pose_checks()
    print("[JUMP-MOTION-CONTRACT] checks=%d failed=%d"%[checks,failed]);AudioManager.request_quit(failed)

# Load a real neutral body module and the same authored standing keyframe used in game.
func _pose_checks() -> void:
    var model := (load(BODY) as PackedScene).instantiate()
    add_child(model)
    var sk := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
    var clip := load(IDLE) as Animation
    for t in clip.get_track_count():
        var path := clip.track_get_path(t)
        if path.get_subname_count() != 1: continue
        var bone := sk.find_bone(path.get_subname(0))
        if bone < 0: continue
        match clip.track_get_type(t):
            Animation.TYPE_POSITION_3D:
                sk.set_bone_pose_position(bone, clip.position_track_interpolate(t, 0.0))
            Animation.TYPE_ROTATION_3D:
                sk.set_bone_pose_rotation(bone, clip.rotation_track_interpolate(t, 0.0))
            Animation.TYPE_SCALE_3D:
                sk.set_bone_pose_scale(bone, clip.scale_track_interpolate(t, 0.0))
    sk.force_update_all_bone_transforms()
    var base := Solver.snapshot(sk)
    var j := Jump.new()
    j.build(sk, base)
    var head := sk.find_bone("head")
    var pelvis := sk.find_bone("pelvis")
    var idle := _sample(j, sk, base, .016, true, 0)
    var first := _sample(j, sk, base, .016, false, -.05)
    var early := _sample(j, sk, base, .025, false, -.3)
    var middle := _sample(j, sk, base, .025, false, -.5)
    var contact := _sample(j, sk, base, .016, true, 0)
    var absorb := _sample(j, sk, base, .060, true, 0)
    ok(head >= 0 and sk.get_bone_pose(head).is_equal_approx(base[head]), "head local pose stays authored")
    ok(sk.get_bone_pose(pelvis).basis.is_equal_approx(base[pelvis].basis), "pelvis does not change orientation")
    _sample(j, sk, base, .100, true, 0)
    var restored := _sample(j, sk, base, .065, true, 0)
    ok(not j.active(), "short fall recovers fully")
    # Long powered flight still reaches, then keeps, the original flight shape.
    var powered := _sample(j, sk, base, .016, false, 5)
    var full := _sample(j, sk, base, .100, false, 4)
    var hold := _sample(j, sk, base, .050, false, -1)
    var full_contact := _sample(j, sk, base, .016, true, 0)
    var rebuilt := Jump.new()
    rebuilt.build(sk, base)
    rebuilt.build(sk, base)
    _sample(rebuilt, sk, base, .016, true, 0)
    _sample(rebuilt, sk, base, .016, false, -.05)
    var rebuilt_early := _sample(rebuilt, sk, base, .025, false, -.3)
    for i in 2:
        var side := "left" if i == 0 else "right"
        var flight_distance := idle[i].distance_to(full[i])
        ok(flight_distance > .04, side + " fixture exercises a visible authored flight pose")
        ok(first[i].distance_to(idle[i]) < .0001, side + " no foot pop on loss of support")
        ok(early[i].distance_to(idle[i]) > .001 and early[i].distance_to(idle[i]) < middle[i].distance_to(idle[i]), side + " eases farther over subsequent frames")
        ok(middle[i].distance_to(idle[i]) < flight_distance, side + " partial fall does not instantly tuck")
        ok(contact[i].distance_to(middle[i]) < .0001, side + " short contact starts from observed partial pose")
        ok(absorb[i].distance_to(contact[i]) > .001, side + " contact develops into the settle pose")
        ok(restored[i].distance_to(idle[i]) < .0001, side + " returns to authored stance")
        ok(powered[i].distance_to(idle[i]) < .0001, side + " powered launch begins at stance")
        ok(hold[i].distance_to(full[i]) < .0001 and full_contact[i].distance_to(full[i]) < .0001, side + " full flight holds and maintains touchdown continuity")
        ok(rebuilt_early[i].distance_to(early[i]) < .0001, side + " rebuilding cached bones does not double-blend")
    model.free()

# As in the real character pipeline, rebuild the source pose before each overlay.
func _sample(j: Jump, sk: Skeleton3D, base: Array[Transform3D], delta: float, grounded: bool, speed: float) -> PackedVector3Array:
    Solver.apply(sk, base)
    j.advance(delta, grounded, speed)
    j.apply(sk)
    sk.force_update_all_bone_transforms()
    return PackedVector3Array([sk.get_bone_global_pose(sk.find_bone("foot.L")).origin, sk.get_bone_global_pose(sk.find_bone("foot.R")).origin])
