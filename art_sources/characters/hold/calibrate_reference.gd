extends SceneTree
## Extracts the unchanged imported reference wrist/bind/head frames, not a hand-typed rig remap.
const A=preload("res://scripts/characters/wardrobe/character_wardrobe_study.gd")
func _initialize() -> void:call_deferred("run")
func rows(t:Transform3D) -> Array:
    return [[t.basis.x.x,t.basis.y.x,t.basis.z.x,t.origin.x],[t.basis.x.y,t.basis.y.y,t.basis.z.y,t.origin.y],[t.basis.x.z,t.basis.y.z,t.basis.z.z,t.origin.z],[0,0,0,1]]
func run() -> void:
    var actor:=A.new();root.add_child(actor)
    if not actor.load_failure.is_empty():quit(1);return
    actor.play_study_clip("aim_idle",0.0);actor.animation_player.seek(0.0,true);actor.animation_player.pause();actor.skeleton.force_update_all_bone_transforms()
    var sk:Skeleton3D=actor.skeleton
    var right:=sk.get_bone_global_pose(sk.find_bone("wrist.R"))
    var left:=sk.get_bone_global_pose(sk.find_bone("wrist.L"))
    var inverse:=right.affine_inverse()
    var mesh:MeshInstance3D=actor.weapon_meshes[0]
    var bind:=-1
    for i in mesh.skin.get_bind_count():
        var name:=mesh.skin.get_bind_name(i)
        if (not name.is_empty() and name=="wrist.R") or (name.is_empty() and mesh.skin.get_bind_bone(i)==sk.find_bone("wrist.R")):bind=i
    if bind<0:quit(1);return
    var shoulder:=sk.get_bone_global_pose(sk.find_bone("shoulder01.R")).origin
    var result:Dictionary={"reference_skin_matrix":rows(right*mesh.skin.get_bind_pose(bind)),"reference_wrist_matrix":rows(right),"reference_head_matrix":rows(sk.get_bone_global_pose(sk.find_bone("head"))),"support_in_primary":rows(inverse*left),"reference_shoulder":[shoulder.x,shoulder.y,shoulder.z]}
    var points:Dictionary={"butt":Vector3(-.145,1.55,.198),"sight_rear":Vector3(-.145,1.617,.383),"sight_front":Vector3(-.145,1.617,.417),"muzzle":Vector3(-.145,1.535,.949)}
    for key:String in points:
        var v:Vector3=inverse*points[key];result[key]=[v.x,v.y,v.z]
    var output:=FileAccess.open("res://art_sources/characters/hold/reference-frame.json",FileAccess.WRITE);output.store_string(JSON.stringify(result,"  ")+"\n");output.close()
    actor.free();print("HOLD_REFERENCE_DONE");quit()
