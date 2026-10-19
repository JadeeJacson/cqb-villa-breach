extends SceneTree
## Dumps glove/sleeve vertices skinned on the CPU with the engine skin binds/bone poses (headless has
## no GPU skin; bake_mesh_from_current_skeleton_pose is unavailable there)
## and weapon/magazine/optic triangles in one world frame for the surface audit. Not an IK metric.
## Env: CQB_SURFACE_OUT=<dir>, CQB_SURFACE_VIEW=<view script>, CQB_SURFACE_MODE=ads|reload
var view
func _initialize() -> void:call_deferred("run")
func meshes(node: Node,out: Array) -> void:
    if node is MeshInstance3D and node.visible and node.mesh!=null:out.append(node)
    for c in node.get_children():meshes(c,out)
func dominant(mi: MeshInstance3D) -> PackedStringArray:
    var arrays=mi.mesh.surface_get_arrays(0);var bones: PackedInt32Array=arrays[Mesh.ARRAY_BONES];var weights: PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
    var n=arrays[Mesh.ARRAY_VERTEX].size();var per=bones.size()/n;var out=PackedStringArray()
    for v in n:
        var best=0;var bw=-1.0
        for k in per:
            if weights[v*per+k]>bw:bw=weights[v*per+k];best=bones[v*per+k]
        out.append(String(mi.skin.get_bind_name(best)) if mi.skin.get_bind_name(best)!=&"" else view.skeleton.get_bone_name(mi.skin.get_bind_bone(best)))
    return out
func skinned(mi: MeshInstance3D) -> PackedVector3Array:
    # CPU linear-blend skinning with the same skin binds the renderer uses (headless has no GPU skin).
    var arrays=mi.mesh.surface_get_arrays(0);var src: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var bones: PackedInt32Array=arrays[Mesh.ARRAY_BONES];var weights: PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS];var per=bones.size()/src.size()
    var sk: Skeleton3D=view.skeleton;var xf=[]
    for i in mi.skin.get_bind_count():
        var bone=mi.skin.get_bind_bone(i)
        if mi.skin.get_bind_name(i)!=&"":bone=sk.find_bone(mi.skin.get_bind_name(i))
        xf.append(sk.get_bone_global_pose(bone)*mi.skin.get_bind_pose(i))
    var to_world=sk.global_transform;var out=PackedVector3Array()
    for v in src.size():
        var acc=Vector3.ZERO;var total=0.0
        for k in per:
            var w=weights[v*per+k]
            if w>0.0:acc+=w*(xf[bones[v*per+k]]*src[v]);total+=w
        out.append(to_world*(acc/maxf(total,1e-6)))
    return out
func xf(t: Transform3D) -> Array:
    return [t.basis.x.x,t.basis.y.x,t.basis.z.x,t.origin.x,t.basis.x.y,t.basis.y.y,t.basis.z.y,t.origin.y,t.basis.x.z,t.basis.y.z,t.basis.z.z,t.origin.z]
func run() -> void:
    var out_dir=OS.get_environment("CQB_SURFACE_OUT");DirAccess.make_dir_recursive_absolute(out_dir)
    var mode=OS.get_environment("CQB_SURFACE_MODE")
    var script=load(OS.get_environment("CQB_SURFACE_VIEW"))
    var eye=Node3D.new();eye.position=Vector3(0,1.62,0);root.add_child(eye)
    view=script.new();view.automatic=false;eye.add_child(view)
    var cam=Camera3D.new();eye.add_child(cam);view.camera=cam
    if not view.failure.is_empty():push_error(view.failure);quit(1);return
    var arm_meshes=[];meshes(view.arms,arm_meshes)
    var header={"meshes":{},"samples":[]}
    for mi in arm_meshes:header.meshes[mi.name]={"dominant":dominant(mi),"count":mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()}
    # Rig data for the offline grip solver: bind-space vertices, skin binds, bone hierarchy.
    var rig={"bones":[],"meshes":{}}
    for b in view.skeleton.get_bone_count():rig.bones.append({"name":view.skeleton.get_bone_name(b),"parent":view.skeleton.get_bone_parent(b)})
    for mi in arm_meshes:
        var arrays=mi.mesh.surface_get_arrays(0);var binds=[]
        for i in mi.skin.get_bind_count():
            var bone=mi.skin.get_bind_bone(i)
            if mi.skin.get_bind_name(i)!=&"":bone=view.skeleton.find_bone(mi.skin.get_bind_name(i))
            binds.append({"bone":bone,"pose":xf(mi.skin.get_bind_pose(i))})
        rig.meshes[mi.name]={"binds":binds,"per":arrays[Mesh.ARRAY_BONES].size()/arrays[Mesh.ARRAY_VERTEX].size(),"mesh_to_skeleton":xf(view.skeleton.global_transform.affine_inverse()*mi.global_transform)}
        FileAccess.open(out_dir+"/rig-%s-vertex.f32"%mi.name,FileAccess.WRITE).store_buffer((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).to_byte_array())
        FileAccess.open(out_dir+"/rig-%s-bones.i32"%mi.name,FileAccess.WRITE).store_buffer((arrays[Mesh.ARRAY_BONES] as PackedInt32Array).to_byte_array())
        FileAccess.open(out_dir+"/rig-%s-weights.f32"%mi.name,FileAccess.WRITE).store_buffer((arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array).to_byte_array())
    FileAccess.open(out_dir+"/rig.json",FileAccess.WRITE).store_string(JSON.stringify(rig))
    var samples=view.surface_samples(mode) if view.has_method("surface_samples") else [["rest",0.0],["hip",0.0],["mid",.5],["ads",1.0]]
    for s in samples:
        if s[0]=="rest":
            view.skeleton.reset_bone_poses();view.skeleton.force_update_all_bone_transforms()
        elif view.has_method("apply_surface_sample"):view.apply_surface_sample(s)
        else:view.sample(s[1])
        await process_frame
        var entry={"label":s[0],"arms":{},"props":{}}
        for mi in arm_meshes:
            var pts=skinned(mi);var f=FileAccess.open(out_dir+"/%s-%s.f32"%[s[0],mi.name],FileAccess.WRITE);f.store_buffer(pts.to_byte_array());entry.arms[mi.name]=pts.size()
        var props=[];meshes(view.weapon,props)
        if view.get("magazine_node")!=null and not view.weapon.is_ancestor_of(view.magazine_node):meshes(view.magazine_node,props)
        if view.get("spare_node")!=null and not view.weapon.is_ancestor_of(view.spare_node):meshes(view.spare_node,props)
        for mi in props:
            var faces: PackedVector3Array=mi.mesh.get_faces();var w=PackedVector3Array()
            for p in faces:w.append(mi.global_transform*p)
            var group=view.surface_group(mi) if view.has_method("surface_group") else ("magazine" if str(mi.get_path()).contains("Magazine") else "weapon")
            var key="%s-%s"%[group,str(mi.get_instance_id())]
            var f=FileAccess.open(out_dir+"/%s-%s.f32"%[s[0],key],FileAccess.WRITE);f.store_buffer(w.to_byte_array());entry.props[key]={"tris":w.size()/3,"group":group,"path":str(mi.get_path())}
        entry.contact_error=view.contact_error.duplicate()
        entry.skeleton_global=xf(view.skeleton.global_transform)
        entry.local_pose=[]
        for b in view.skeleton.get_bone_count():
            var q=view.skeleton.get_bone_pose_rotation(b);var pp=view.skeleton.get_bone_pose_position(b);var sc=view.skeleton.get_bone_pose_scale(b)
            entry.local_pose.append([pp.x,pp.y,pp.z,q.x,q.y,q.z,q.w,sc.x,sc.y,sc.z])
        entry.joints={}
        for b in view.skeleton.get_bone_count():
            var bn=view.skeleton.get_bone_name(b)
            if bn.begins_with("lowerarm") or bn.begins_with("wrist") or bn.begins_with("upperarm") or bn.begins_with("finger") or bn.begins_with("metacarpal"):
                var t=view.skeleton.global_transform*view.skeleton.get_bone_global_pose(b);entry.joints[bn]=[t.origin.x,t.origin.y,t.origin.z,t.basis.y.x,t.basis.y.y,t.basis.y.z]
        header.samples.append(entry)
    var hf=FileAccess.open(out_dir+"/header.json",FileAccess.WRITE);hf.store_string(JSON.stringify(header))
    print("SURFACE_DUMP_DONE ",header.samples.size())
    quit(0)
