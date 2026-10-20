extends RefCounted
## Ordered action layer after base locomotion/aim; no processing or gameplay RNG.
const Solver=preload("res://scripts/characters/hold/pose_solver.gd")
static func weapon_carry(sk:Skeleton3D,support:Transform3D,ready:float,run:float,phase:float,aim_elevation:float,butt_local:Vector3) -> void:
    var chest:=sk.find_bone("spine02")
    var wave:=sin(phase*TAU)
    var twice:=sin(phase*TAU*2.0)
    # A two-handed rifle run, not the large empty-handed arm pump. Shoulders
    # counter gait; the elbows absorb a small shared grip path below the chest.
    var chest_frame:=sk.get_bone_global_pose(chest)
    var counter:=Basis(Vector3.UP,-wave*.045*run)*Basis(Vector3.BACK,wave*.025*run)
    Solver.set_global_basis(sk,chest,counter*chest_frame.basis)
    var hand:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
    # Existing prop contract's butt is kept near the shoulder while muzzle dips.
    # Rotate complete grip/prop, then solve both arms: never tilt only the gun.
    var butt:=hand*butt_local
    var actual:=hand.basis.y.normalized()
    var elevation:=lerpf(aim_elevation,deg_to_rad(-35.0),ready)-deg_to_rad(8.0)*run+twice*.025*run
    var flat:=Vector3(actual.x,0,actual.z).normalized()
    var desired:=flat*cos(elevation)+Vector3.UP*sin(elevation)
    var rotation:=Basis(Quaternion(actual,desired.normalized()))
    var goal:=Transform3D(rotation*hand.basis,butt+rotation*(hand.origin-butt))
    goal.origin+=Vector3(0,-.018*ready+.018*twice*run,-.016*run)
    for side:String in ["R","L"]:
        var shoulder:=Solver.point(sk,"upperarm01."+side)
        var pole:=shoulder+Vector3(-.16,-.40,.02+wave*.025*run) if side=="R" else shoulder+Vector3(.15,-.25,.12-wave*.025*run)
        Solver.arm(sk,side,goal if side=="R" else goal*support,pole)
static func orient_head(sk:Skeleton3D,world_direction:Vector3) -> void:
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
        Solver.set_global_basis(sk,bone,partial*sk.get_bone_global_pose(bone).basis)
