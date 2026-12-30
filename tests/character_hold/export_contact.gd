extends "res://tests/character_wardrobe/deform_probe.gd"
## Export actual CPU-skinned triangles for independent stock/body contact checks.
func probe() -> void:
    var actor:=preload("res://scripts/characters/hold/hold_study.gd").new()
    add_child(actor)
    if not actor.load_failure.is_empty():get_tree().quit(1);return
    var contract:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/characters/hold/prop-contract.json"))
    var frames:Array=[]
    for clip:String in actor.ARMED:
        for fraction:float in [0.0,.33,.67]:
            actor.play_study_clip(clip,0.0)
            actor.animation_player.seek(actor.animation_player.get_animation("hold/"+clip).length*fraction,true)
            actor.animation_player.pause();actor.skeleton.force_update_all_bone_transforms()
            frames.append(export_frame(actor,contract,clip+"/"+str(fraction)))
    for target:String in ["aim_idle","crouch_ready","crouch_aim"]:
        actor.play_study_clip("ready_idle",0.0)
        if not actor.request_armed_state(target,.32):get_tree().quit(2);return
        actor.animation_player.advance(.16);actor.animation_player.pause()
        actor.skeleton.force_update_all_bone_transforms()
        frames.append(export_frame(actor,contract,"bridge/"+target))
    var output:=OS.get_environment("M3_HOLD_CONTACT_EXPORT")
    if output.is_empty():get_tree().quit(3);return
    var file:=FileAccess.open(output,FileAccess.WRITE)
    if file==null:get_tree().quit(4);return
    file.store_string(JSON.stringify(frames));file.close()
    print("HOLD_CONTACT_EXPORT_DONE frames=",frames.size())
    actor.queue_free();await get_tree().process_frame;get_tree().quit(0)
func export_frame(actor:Node3D,contract:Dictionary,label:String) -> Dictionary:
    var result:Dictionary={"label":label,"stock":[],"body":[]}
    for mesh:MeshInstance3D in actor.meshes:
        if String(mesh.name).begins_with("Cuffs"):continue
        # Glove/prop contact is intentional; verify torso, head, garment and equipment.
        if String(mesh.name).begins_with("Articulated_Gloves"):continue
        for surface in mesh.mesh.get_surface_count():
            var arrays:=mesh.mesh.surface_get_arrays(surface)
            var points:=skin_vertices(mesh,actor.skeleton,arrays)
            var vertices:Array=[]
            for p:Vector3 in points:vertices.append([p.x,p.y,p.z])
            var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
            if String(mesh.name).begins_with("TrainingRifle"):
                var selected:Array=[]
                for face:int in contract.stock_face_indices.get(str(surface),[]):
                    selected.append(indices[face*3]);selected.append(indices[face*3+1]);selected.append(indices[face*3+2])
                if not selected.is_empty():result.stock.append({"vertices":vertices,"indices":selected})
            else:result.body.append({"name":String(mesh.name),"surface":surface,"vertices":vertices,"indices":Array(indices)})
    return result