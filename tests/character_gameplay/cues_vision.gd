extends Node3D
const S=preload("res://scripts/characters/hold/pose_solver.gd")
var checks:=0
var failed:=0
func ok(value:bool,label:String) -> void:
    checks+=1
    if not value:failed+=1;push_error(label)
    print("CUE_VISION_CHECK ",label,": ",value)
func _ready() -> void:run.call_deferred()
func run() -> void:
    Effects.level_root=self
    var e:=Enemy.new();var buddy:=Buddy.new();add_child(e);add_child(buddy)
    for n:Node in [e,buddy]:n.set_process(false);n.set_physics_process(false)
    buddy.position=Vector3(4,0,-2);e.state=Enemy.State.COMBAT;e.target=buddy;e._has_los=true;e._post_set=true
    for i in 90:e._update_rig(1.0/60)
    await get_tree().physics_frame
    ok(e._can_see_node(buddy),"actual visible head cone permits target on turned-head side")
    ok(e._eye_pos().distance_to(e._rig.gaze_origin())<.00001,"LOS originates at actual fixed-step skull/eye readback")
    var q:Quaternion=e._rig.actor.skeleton.get_bone_pose_rotation(e._rig.actor.skeleton.find_bone("head"))
    for i in 100:e._process(.001)
    ok(q.is_equal_approx(e._rig.actor.skeleton.get_bone_pose_rotation(e._rig.actor.skeleton.find_bone("head"))),"render frames never advance enemy skeleton or visual sight")
    buddy.position=Vector3(-4,0,4)
    await get_tree().physics_frame
    ok(not e._can_see_node(buddy),"combat no longer sees behind actual head")
    var old_yaw:=e.rotation.y;e._has_los=false;buddy.position=Vector3(-6,0,5)
    e._update_gun_aim(.1)
    ok(is_equal_approx(e.rotation.y,old_yaw),"lost LOS gun aim cannot rotate root toward live hidden target")
    e._has_los=true
    buddy.position=Vector3(4,0,-2)
    var wall:=StaticBody3D.new();var cs:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(1.2,3,1.2);cs.shape=box;wall.add_child(cs);wall.position=Vector3(2,1,-1);add_child(wall)
    await get_tree().physics_frame;await get_tree().physics_frame
    ok(not e._can_see_node(buddy),"head-facing does not bypass opaque wall LOS")
    wall.free()
    var r=buddy._rig;var sk:Skeleton3D=r.actor.skeleton
    r.set_pose_named("relaxed");r.set_gaze_target(Vector3.ZERO,false);r.ack_safe=true;r.gesture_safe=true
    for i in 60:r.update(1.0/60,0)
    var normal:=S.point(sk,"wrist.L");var right:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
    seed(221);var expected:=randf();seed(221)
    ok(r.cue.request(buddy.global_position+Vector3(-1,1.6,-2),true),"safe acknowledgement accepts once")
    ok(not r.cue.request(Vector3.ZERO,true),"cue cooldown prevents repeated command flapping")
    for i in 35:r.update(1.0/60,0)
    ok(S.point(sk,"wrist.L").y>normal.y+.15,"OK frees support hand and raises it by shoulder")
    var thumb:=sk.get_bone_global_pose(sk.find_bone("finger1-3.L"))*Vector3(0,.021,0)
    var index:=sk.get_bone_global_pose(sk.find_bone("finger2-3.L"))*Vector3(0,.021,0)
    print("OK_RING_METRIC separation_m=",thumb.distance_to(index))
    ok(thumb.distance_to(index)<.012,"OK thumb and index form real native finger contact")
    ok(r.cue.nod_pitch()>deg_to_rad(5),"acknowledgement includes short visible nod")
    ok(rad_to_deg(asin((sk.global_basis*sk.get_bone_global_pose(sk.find_bone("wrist.R")).basis.y).y))< -25,"OK keeps gun in right hand muzzle-down")
    ok(is_equal_approx(randf(),expected),"cue animation consumes no global gameplay RNG")
    r.ack_safe=false;r.update(1.0/60,0)
    ok(r.cue.kind=="return","combat/critical cues cancel into short safe return, not snap")
    for i in 60:r.update(1.0/60,0)
    var hand:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
    ok((hand*r.actor.support_grip).origin.distance_to(S.point(sk,"wrist.L"))<.03,"both hands rejoin weapon after cue interruption")
    # Physics method owns skin even with no player/AI target. Render frame counts
    # do not change the result when the exact same fixed steps are supplied.
    var samples:Array[Vector3]=[]
    for render_count:int in [0,1,4]:
        var subject:=Enemy.new();add_child(subject);subject.set_process(false);subject.set_physics_process(false);subject._post_set=true;subject.state=Enemy.State.COMBAT;subject.target=buddy;subject._has_los=true
        for i in 60:
            subject._physics_process(1.0/60)
            for j in render_count:subject._process(1.0/float(60*maxi(1,render_count)))
        samples.append(subject._rig.gaze_forward());subject.free()
    ok(samples[0].distance_to(samples[1])<.00001 and samples[0].distance_to(samples[2])<.00001,"same fixed steps yield same head/sight across render cadences")
    buddy._has_los=true;buddy._target=e;buddy._mag=30;buddy._burst_left=1;buddy._fire_cooldown=0
    buddy._rig.set_pose_named("relaxed")
    for i in 60:buddy._rig.update(1.0/60,0)
    var ammo:=buddy._mag
    buddy._tick_firing(.1)
    ok(buddy._mag==ammo,"muzzle not aligned during carry/turn cannot spend a sideways shot")
    e.free();buddy.free()
    print("[CUES-VISION] checks=%d failed=%d"%[checks,failed]);get_tree().quit(failed)
