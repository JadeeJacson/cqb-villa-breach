extends SceneTree
const Adapter = preload("res://scripts/characters/ak_integration/ak_character_adapter.gd")
const IK = preload("res://scripts/characters/ak_integration/ak_contact_ik.gd")
class PoseSource extends Adapter:
    func _weapon_pose() -> Transform3D:
        var w := smoothstep(0.0,1.0,aim_weight)
        var hip := Transform3D(Basis(Vector3.UP,-0.045)*Basis(Vector3.RIGHT,-0.10),Vector3(0.18,1.35,-0.25))
        var ads := Transform3D(Basis.IDENTITY,Vector3(0,1.440,-0.25))
        return Transform3D(hip.basis.slerp(ads.basis,w),hip.origin.lerp(ads.origin,w))
func _initialize() -> void:
    call_deferred("run")
func pack(t: Transform3D) -> Array:
    return [[t.basis.x.x,t.basis.y.x,t.basis.z.x,t.origin.x],[t.basis.x.y,t.basis.y.y,t.basis.z.y,t.origin.y],[t.basis.x.z,t.basis.y.z,t.basis.z.z,t.origin.z],[0,0,0,1]]
func run() -> void:
    var source := PoseSource.new()
    source.automatic = false
    root.add_child(source)
    if not source.failure.is_empty(): push_error(source.failure);quit(1);return
    var skeleton: Skeleton3D = source.actor.skeleton
    var data := {"schema":1,"duration":0.40,"fps":60,"rest":{},"frames":[],"contacts":{},"wrist_reference":{},"failures":[]}
    for b in skeleton.get_bone_count(): data.rest[skeleton.get_bone_name(b)] = pack(skeleton.global_transform*skeleton.get_bone_global_rest(b))
    for side in ["R","L"]:
        var c: Vector3 = source.hand_contact[side]
        data.contacts[side] = [c.x,c.y,c.z]
        data.wrist_reference[side] = pack(Transform3D(source.wrist_reference[side],Vector3.ZERO))
    for f in range(25):
        source.aim_weight = float(f)/24.0
        source.sample_pose()
        var frame := {"frame":f,"time":float(f)/60.0,"weapon":pack(source.weapon.transform),"bones":{},"right_error":source.right_error,"left_error":source.left_error}
        for b in skeleton.get_bone_count(): frame.bones[skeleton.get_bone_name(b)]=pack(IK.world(skeleton,b))
        data.frames.append(frame)
    data.failures = source.solver_failures
    var file := FileAccess.open(OS.get_environment("CQB_FPS_POSES"),FileAccess.WRITE)
    file.store_string(JSON.stringify(data))
    print("FPS_POSES_DONE solver_failures=",data.failures.size())
    source.queue_free();quit(0 if data.failures.is_empty() else 1)
