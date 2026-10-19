extends "res://scripts/characters/ragdoll/character_ragdoll.gd"
## Diagnostic only. Extends observation to12s; never changes shipped4s cap.
func _bind_joints_current_pose()->void:
    super._bind_joints_current_pose()
    if OS.get_environment("DIAG_FREE_ANGLES")=="1":
        for body:PhysicalBone3D in bodies.values():
            if body.joint_type!=PhysicalBone3D.JOINT_TYPE_6DOF:continue
            for axis in ["x","y","z"]:body.set("joint_constraints/"+axis+"/angular_limit_enabled",false)
func _physics_process(delta:float)->void:
    if state!="simulating":return
    for pair in _damping_pairs:
        if pair[2]>0:JointDamping.apply_pair(pair[0],pair[1],pair[2],delta)
    elapsed+=delta
    var resting:=true
    for body:PhysicalBone3D in bodies.values():
        if body.linear_velocity.length()>=REST_LINEAR or body.angular_velocity.length()>=REST_ANGULAR:resting=false
    rest_elapsed=rest_elapsed+delta if resting else 0.0
    if rest_elapsed>=REST_SECONDS:freeze("natural")
    elif elapsed>=12:freeze("diagnostic_12s_forced")
