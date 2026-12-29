extends RefCounted
## Ordered action layer after base locomotion/aim; no processing or gameplay RNG.
const Solver=preload("res://scripts/characters/hold/pose_solver.gd")
static func weapon_carry(sk:Skeleton3D,support:Transform3D,ready:float,run:float,phase:float,aim_elevation:float,butt_local:Vector3,commit:bool=true) -> void:
    var chest:=sk.find_bone("spine02")
    var wave:=sin(phase*TAU)
    var twice:=sin(phase*TAU*2.0)
    # A two-handed rifle run, not the large empty-handed arm pump. Shoulders
    # counter gait; the elbows absorb a small shared grip path below the chest.
    var chest_frame:=sk.get_bone_global_pose(chest)
    var counter:=Basis(Vector3.UP,-wave*.045*run)*Basis(Vector3.BACK,wave*.025*run)
    Solver.set_global_basis(sk,chest,counter*chest_frame.basis,commit)
    var hand:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
    # Existing prop contract's butt is kept near the shoulder while muzzle dips.
    # Rotate complete grip/prop, then solve both arms: never tilt only the gun.
    var butt:=hand*butt_local
    var actual:=hand.basis.y.normalized()
    var elevation:=aim_elevation+deg_to_rad(-35.0)*ready-deg_to_rad(8.0)*run+twice*.025*run
    var flat:=Vector3(actual.x,0,actual.z).normalized()
    var desired:=flat*cos(elevation)+Vector3.UP*sin(elevation)
    var rotation:=Basis(Quaternion(actual,desired.normalized()))
    var goal:=Transform3D(rotation*hand.basis,butt+rotation*(hand.origin-butt))
    # Keep the shared aim grip slightly low with the softer forward torso;
    # otherwise the primary upper arm creeps above the existing elbow limit.
    goal.origin+=Vector3(0,-.018*ready-.010*(1.0-ready)+.018*twice*run,-.016*run)
    for side:String in ["R","L"]:
        var shoulder:=Solver.point(sk,"upperarm01."+side)
        var pole:=shoulder+Vector3(-.16,-.40,.02+wave*.025*run) if side=="R" else shoulder+Vector3(.15,-.25,.12-wave*.025*run)
        Solver.arm(sk,side,goal if side=="R" else goal*support,pole,commit)
static func orient_head(sk:Skeleton3D,world_direction:Vector3,commit:bool=true) -> void:
    if world_direction.length_squared()<.00001:return
    var desired:Vector3=(sk.global_basis.inverse()*world_direction).normalized()
    var actual:=sk.get_bone_global_pose(sk.find_bone("head")).basis.z.normalized()
    var delta:=Quaternion(actual,desired)
    # Distributed neck articulation, no head translation/scaling and no
    # independent neck writer. Keep the current roll through the minimal turn.
    var names:=["neck01","neck02","neck03","head"]
    var shares:=[.45,.25,.20,.10]
    for i in names.size():
        var bone:=sk.find_bone(names[i])
        var partial:=Basis(Quaternion.IDENTITY.slerp(delta,shares[i]))
        Solver.set_global_basis(sk,bone,partial*sk.get_bone_global_pose(bone).basis,commit)

static func natural_stand(sk:Skeleton3D,weight:float,commit:bool=true) -> void:
    weight=clampf(weight,0,1)
    if weight<.00001:return
    var head_forward:=sk.global_basis*sk.get_bone_global_pose(sk.find_bone("head")).basis.z
    var feet:Dictionary={}
    for side:String in ["L","R"]:feet[side]=sk.get_bone_global_pose(sk.find_bone("foot."+side))
    # Stand over the boots, not locked into the imported straight-knee pose.
    # Only pelvis translation; no scaling or changes to any spine rest offsets.
    var pelvis:=sk.find_bone("pelvis")
    var parent:=sk.get_bone_parent(pelvis)
    var parent_basis:=sk.get_bone_global_pose(parent).basis if parent>=0 else Basis.IDENTITY
    var p:=sk.get_bone_pose_position(pelvis)
    sk.set_bone_pose_position(pelvis,p+parent_basis.inverse()*Vector3(0,-.012*weight,0))
    if commit: sk.force_update_all_bone_transforms()
    # A small hip hinge plus a softer rounded upper back, not a straight or
    # reverse-arched attention stance. Native skeleton +Z is forward.
    for segment:Array in [["spine05","spine01",3.0,12.0],["spine01","neck01",14.0,20.0]]:
        var bone:=sk.find_bone(segment[0])
        var line:=Solver.point(sk,segment[1])-Solver.point(sk,segment[0])
        var correction:=clampf(deg_to_rad(segment[2])-atan2(line.z,line.y),-deg_to_rad(segment[3]),deg_to_rad(segment[3]))*weight
        Solver.set_global_basis(sk,bone,Basis(Vector3.RIGHT,correction)*sk.get_bone_global_pose(bone).basis,commit)
    for side:String in ["L","R"]:
        var pole:=Solver.point(sk,"upperleg01."+side)+Vector3(0,-.3,.5)
        Solver.limb(sk,"upperleg01."+side,"lowerleg01."+side,"foot."+side,feet[side],pole,commit)
    # The correction changes torso balance, not gaze intent. Bound standing has
    # no later gaze pass, so preserve head direction here too.
    orient_head(sk,head_forward,commit)

static func aim_head_toward_weapon(sk:Skeleton3D,weight:float,commit:bool=true) -> void:
    weight=clampf(weight,0.0,1.0)
    if weight<.00001:return
    var head:=sk.get_bone_global_pose(sk.find_bone("head"))
    var forward:=head.basis.z.normalized()
    # Derive gun-side from the actual primary shoulder, not world/screen X.
    # Preserve the full-body lean as the neutral reference, then cant toward it.
    var gun_side:=Solver.point(sk,"upperarm01.R")-Solver.point(sk,"upperarm01.L")
    gun_side=(gun_side-forward*gun_side.dot(forward)).normalized()
    var torso_up:=Solver.point(sk,"neck01")-Solver.point(sk,"spine05")
    torso_up=(torso_up-forward*torso_up.dot(forward)).normalized()
    gun_side=(gun_side-torso_up*gun_side.dot(torso_up)).normalized()
    if gun_side.length_squared()<.5 or torso_up.length_squared()<.5:return
    var wanted_up:Vector3=(torso_up*cos(deg_to_rad(8.0))+gun_side*sin(deg_to_rad(8.0))).normalized()
    var actual_up:Vector3=(head.basis.y-forward*head.basis.y.dot(forward)).normalized()
    var angle:=atan2(forward.dot(actual_up.cross(wanted_up)),actual_up.dot(wanted_up))
    # The imported aim pose may counter-roll during a full 35-degree lean.
    # Allow enough correction to reach the same small gun-side cant there too.
    angle=clampf(angle,-deg_to_rad(45.0),deg_to_rad(45.0))*weight
    var names:=["neck01","neck02","neck03","head"]
    var shares:=[.30,.25,.25,.20]
    for i in names.size():
        var bone:=sk.find_bone(names[i])
        Solver.set_global_basis(sk,bone,Basis(forward,angle*shares[i])*sk.get_bone_global_pose(bone).basis,commit)
    # All rotations are around the gaze ray: no aim retarget, no skull scaling.
