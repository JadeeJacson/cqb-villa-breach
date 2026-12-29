extends RefCounted
## Capture only the actual skin/lips/eyes/brows at the modifier signal, where
## Godot exposes the final pose. No rendering approximation, guide or sphere.
const SkinReview:=preload("res://tests/visuals/neutral_rest_review_export.gd")
const SURFACES:=["Skin_PBR","Lip","Eye_Sclera","Eye_Iris","Eye_Pupil","Eyebrow"]
static func save(anchor:Node,actor:Node3D,path:String)->bool:
    var group:=Node3D.new();group.name="PortraitGlanceReview";anchor.add_child(group)
    var present:={}
    var eyelid_weights:Array=[]
    for part:MeshInstance3D in actor.meshes:
        if not part.is_visible_in_tree():continue
        var wanted:Array[int]=[]
        for j in part.mesh.get_surface_count():
            var material:=part.get_active_material(j)
            if material!=null and String(material.resource_name) in SURFACES:wanted.append(j)
        if wanted.is_empty():continue
        # This proof captures skeletal posing, not an overlapping morph.
        # Fail closed rather than silently exporting a neutral mouth/eyelid.
        for shape in part.get_blend_shape_count():
            if absf(part.get_blend_shape_value(shape))>.00001:group.free();return false
        var proof:=SkinReview.bake(part,actor.skeleton)
        if not proof.get("ok",false):group.free();return false
        var source:ArrayMesh=proof.mesh
        var mesh:=ArrayMesh.new()
        for j in wanted:
            var m:=part.get_active_material(j)
            if present.has(m.resource_name):group.free();return false
            present[m.resource_name]=true
            var baked:=source.surface_get_arrays(j)
            if path.get_file()=="center.glb" and m.resource_name=="Skin_PBR":
                # Identify any skin assigned to eye.L/R in the actual imported
                # bind table, without assuming a vertex order after GLB export.
                var src:=part.mesh.surface_get_arrays(j)
                var pos:PackedVector3Array=baked[Mesh.ARRAY_VERTEX]
                var ids:PackedInt32Array=src[Mesh.ARRAY_BONES]
                var ws:PackedFloat32Array=src[Mesh.ARRAY_WEIGHTS]
                var stride:=int(ids.size()/pos.size())
                for vi in pos.size():
                    var weight:=0.0
                    for k in stride:
                        var ix:=vi*stride+k
                        if ws[ix]<=0:continue
                        var id:=part.skin.get_bind_bone(ids[ix])
                        if id<0:id=actor.skeleton.find_bone(part.skin.get_bind_name(ids[ix]))
                        if actor.skeleton.get_bone_name(id) in [&"eye.L",&"eye.R"]:weight+=ws[ix]
                    if weight>0:eyelid_weights.append([pos[vi].x,pos[vi].y,pos[vi].z,weight])
            mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,baked)
            mesh.surface_set_material(mesh.get_surface_count()-1,m)
        var mi:=MeshInstance3D.new();mi.name=part.name;mi.mesh=mesh;group.add_child(mi);mi.global_transform=part.global_transform
    if present.size()!=SURFACES.size():group.free();return false
    var doc:=GLTFDocument.new();var state:=GLTFState.new()
    var result:=doc.append_from_scene(group,state)
    if result==OK:result=doc.write_to_filesystem(state,path)
    if result==OK and path.get_file()=="center.glb":
        var f:=FileAccess.open(path.get_base_dir().path_join("eye-weighted-skin.json"),FileAccess.WRITE)
        if f==null or eyelid_weights.is_empty():result=ERR_CANT_CREATE
        else:f.store_string(JSON.stringify(eyelid_weights));f.close()
    group.free()
    return result==OK
