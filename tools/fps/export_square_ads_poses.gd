extends SceneTree
const View=preload("res://scripts/fps/ak/fps_ak_view.gd")
const IK=preload("res://scripts/characters/ak_integration/ak_contact_ik.gd")
class PoseSource extends View:
    func _get_arms_asset() -> String:
        return "res://assets/fps/ak/arms_ads.gltf"
func _initialize() -> void:call_deferred("run")
func matrix(t: Transform3D) -> Array:
    # Author in the original ground-height coordinate system; runtime subtracts eye height.
    t.origin.y+=View.EYE_HEIGHT
    return [[t.basis.x.x,t.basis.y.x,t.basis.z.x,t.origin.x],[t.basis.x.y,t.basis.y.y,t.basis.z.y,t.origin.y],[t.basis.x.z,t.basis.y.z,t.basis.z.z,t.origin.z],[0,0,0,1]]
func run() -> void:
    var view=PoseSource.new();view.automatic=false;root.add_child(view)
    if not view.failure.is_empty():push_error(view.failure);quit(1);return
    var data={"schema":2,"duration":.4,"fps":60,"source":"original FPS glTF geometry and finger pose; new rotation-only arm contact targets", "rest":{},"frames":[],"solver_failures":[],"target_eye_distance_m":View.TARGET_EYE_DISTANCE}
    var reference={"scope":"new desired joint positions before Blender glTF roundtrip; runtime must compare BEFORE contact IK","duration":.4,"frames":[]}
    for b in view.skeleton.get_bone_count():data.rest[view.skeleton.get_bone_name(b)]=matrix(view.skeleton.global_transform*view.skeleton.get_bone_global_rest(b))
    for frame in range(25):
        var amount=float(frame)/24.0;view.sample(amount)
        var row={"frame":frame,"time":float(frame)/60.0,"bones":{}}
        var joints={}
        for b in view.skeleton.get_bone_count():
            var name=view.skeleton.get_bone_name(b);var t=IK.world(view.skeleton,b)
            row.bones[name]=matrix(t)
            if name.begins_with("upperarm") or name.begins_with("lowerarm") or name.begins_with("wrist") or name.begins_with("clavicle") or name.begins_with("finger2-1") or name.begins_with("finger3-1"):
                joints[name]=[t.origin.x,t.origin.y+View.EYE_HEIGHT,t.origin.z]
        data.frames.append(row);reference.frames.append({"time":float(frame)/60.0,"joints":joints})
    data.solver_failures=view.solver_failures
    var path=OS.get_environment("CQB_SQUARE_POSES")
    var f=FileAccess.open(path,FileAccess.WRITE);f.store_string(JSON.stringify(data))
    var r=FileAccess.open("res://assets/fps/ak/square_ads/bake-reference.json",FileAccess.WRITE);r.store_string(JSON.stringify(reference))
    print("SQUARE_POSES_DONE ",JSON.stringify({"frames":25,"bones":view.skeleton.get_bone_count(),"failures":view.solver_failures,"max_contact":view.contact_error}))
    view.queue_free();quit(0 if data.solver_failures.is_empty() else 1)
