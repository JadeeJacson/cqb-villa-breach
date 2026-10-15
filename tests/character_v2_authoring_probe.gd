extends Node
const Actor = preload("res://scripts/characters/v2/character_v2.gd")
var checks := 0
var failures := 0
var actor: Node3D
func check(label: String, okay: bool) -> void:
    checks += 1
    if not okay: failures += 1
    print("%s %s" % ["PASS" if okay else "FAIL",label])
func count_type(node: Node, type_name: String) -> int:
    var total := int(node.is_class(type_name))
    for child in node.get_children(): total += count_type(child,type_name)
    return total
func sample(clip: String, seconds: float) -> void:
    actor.play_study_clip(clip,0.0)
    actor.animation_player.seek(seconds,true)
    actor.animation_player.pause()
    actor.skeleton.force_update_all_bone_transforms()
func pose(name: String) -> Transform3D:
    return actor.skeleton.get_bone_global_pose(actor.skeleton.find_bone(name))
func angle(a: Transform3D, b: Transform3D) -> float:
    return a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion())
func _ready() -> void:
    call_deferred("probe")
func probe() -> void:
    actor = Actor.new()
    actor.asset_root = "res://assets/characters/v2_authoring_probes/"
    actor.initial_clip = "authoring_hand_probe"
    add_child(actor)
    await get_tree().process_frame
    check("explicit independent asset root loads",actor.load_failure.is_empty())
    if not actor.load_failure.is_empty(): finish(); return
    check("one merged Skeleton3D",count_type(actor,"Skeleton3D")==1)
    check("164 original deform bones",actor.skeleton.get_bone_count()==164)
    var helpers := 0
    for i in actor.skeleton.get_bone_count():
        var name := String(actor.skeleton.get_bone_name(i))
        if name.begins_with("CTRL_") or name.begins_with("MCH_"): helpers += 1
    check("authoring helpers not exported as runtime joints",helpers==0)
    check("three exercise clips",actor.manifest["clips"].size()==3)
    check("nine self-contained skin/material modules",actor.meshes.size()==9)
    check("no rifle/cuff prop in exercises",actor.weapon_meshes.is_empty() and actor.cuff_meshes.is_empty())
    for mesh: MeshInstance3D in actor.meshes:
        check("skin/bind contract "+String(mesh.name),mesh.skin!=null and mesh.skin.get_bind_count()==164 and mesh.get_node(mesh.skeleton)==actor.skeleton)
    for clip: String in actor.manifest["clips"]:
        check("two second baked "+clip,is_equal_approx(actor.animation_player.get_animation(clip).length,2.0))
    for side: String in ["L","R"]:
        sample("authoring_hand_probe",0.0)
        var wrist0 := pose("wrist."+side)
        var finger0 := pose("finger3-2."+side)
        sample("authoring_hand_probe",1.0)
        check("wrist rotates in imported clip "+side,angle(wrist0,pose("wrist."+side))>.12)
        check("finger chain rotates in imported clip "+side,angle(finger0,pose("finger3-2."+side))>.15)
        sample("authoring_body_foot_probe",0.0)
        var foot0 := pose("foot."+side)
        var toe0 := pose("toe3-1."+side)
        sample("authoring_body_foot_probe",1.0)
        check("ankle rotation survives baking "+side,angle(foot0,pose("foot."+side))>.20)
        check("shoe forefoot bone rotates "+side,angle(toe0,pose("toe3-1."+side))>.20)
    sample("authoring_reach_probe",0.0)
    var hand0 := pose("wrist.L")
    sample("authoring_reach_probe",1.0)
    check("left hand reach exceeds 15cm",hand0.origin.distance_to(pose("wrist.L").origin)>.15)
    sample("authoring_body_foot_probe",0.0)
    var pelvis0 := pose("pelvis")
    sample("authoring_body_foot_probe",1.0)
    check("pelvis displacement survives controls bake",pelvis0.origin.distance_to(pose("pelvis").origin)>.03)
    # Actual imported shoe skin samples, not names or empty toe bones.
    for side: String in ["L","R"]:
        var samples: Array[Dictionary] = []
        var foot_index: int = actor.skeleton.find_bone("foot."+side)
        var toe_index: int = actor.skeleton.find_bone("toe3-1."+side)
        for mesh: MeshInstance3D in actor.meshes:
            if not String(mesh.name).begins_with("Equipment_BoneBound"): continue
            for surface in mesh.mesh.get_surface_count():
                var arrays := mesh.mesh.surface_get_arrays(surface)
                var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
                var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
                var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
                for v in vertices.size():
                    var toe_weight := 0.0
                    for j in 4:
                        var bind: int = bones[v*4+j]
                        var name: StringName = mesh.skin.get_bind_name(bind)
                        var index: int = actor.skeleton.find_bone(name) if not name.is_empty() else mesh.skin.get_bind_bone(bind)
                        if index==toe_index: toe_weight += weights[v*4+j]
                    if toe_weight>.3:
                        samples.append({"v":vertices[v],"skin":mesh.skin,"weights":weights.slice(v*4,v*4+4),"binds":bones.slice(v*4,v*4+4)})
        check("shoe toe-weighted surface coverage "+side,samples.size()>20)
        sample("authoring_body_foot_probe",0.0)
        var initial := skin_points(samples)
        sample("authoring_body_foot_probe",1.0)
        var moved := skin_points(samples)
        var maximum := 0.0
        for i in initial.size(): maximum=maxf(maximum,initial[i].distance_to(moved[i]))
        check("actual imported shoe vertices deform "+side,maximum>.01 and maximum<.20)
    finish()
func skin_points(samples: Array[Dictionary]) -> Array[Vector3]:
    var points: Array[Vector3] = []
    for row: Dictionary in samples:
        var p := Vector3.ZERO
        var skin: Skin = row["skin"]
        for j in 4:
            var bind: int = row["binds"][j]
            var name: StringName = skin.get_bind_name(bind)
            var index: int = actor.skeleton.find_bone(name) if not name.is_empty() else skin.get_bind_bone(bind)
            p += (actor.skeleton.get_bone_global_pose(index)*skin.get_bind_pose(bind)*row["v"])*row["weights"][j]
        points.append(p)
    return points
func finish() -> void:
    print("CHARACTER_V2_AUTHORING_DONE checks=%d failures=%d" % [checks,failures])
    get_tree().quit(0 if failures==0 else 1)
