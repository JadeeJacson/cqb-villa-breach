extends RefCounted
## Isolate one actually placed tree in local space. The scene and source shader
## are unchanged; this proof samples the real engine's current morph mix.
static func save(anchor:Node,tree:Node3D,path:String)->bool:
    var copy:=Node3D.new();copy.name="VillaGardenCanopy";anchor.add_child(copy)
    for source:MeshInstance3D in tree.find_children("*","MeshInstance3D",true,false):
        if not source.is_visible_in_tree():continue
        var mi:=MeshInstance3D.new()
        mi.name=source.name
        mi.mesh=source.bake_mesh_from_current_blend_shape_mix() if source.get_blend_shape_count()>0 else source.mesh
        if mi.mesh==null:mi.free();copy.free();return false
        copy.add_child(mi);mi.transform=tree.global_transform.affine_inverse()*source.global_transform
        for j in mi.mesh.get_surface_count():mi.set_surface_override_material(j,source.get_active_material(j))
    var doc:=GLTFDocument.new();var st:=GLTFState.new();var err:=doc.append_from_scene(copy,st)
    if err==OK:err=doc.write_to_filesystem(st,path)
    copy.free();return err==OK
