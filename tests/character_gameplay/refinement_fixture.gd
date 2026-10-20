extends RefCounted
## Real imported skin/bones, isolated from AI. No surrogate anatomy or gameplay.
const S=preload("res://scripts/characters/hold/pose_solver.gd")
const MODULES=["assets/characters/v2/parts/00_Skin_HeadNeck.gltf","assets/characters/v2/parts/01_Articulated_Gloves.gltf","assets/characters/hold/parts/02_Combat_Shirt_Left.gltf","assets/characters/hold/parts/02_Combat_Shirt_Right.gltf","assets/characters/wardrobe/parts/03_Combat_Trousers.gltf","assets/characters/v2/parts/05_Equipment_BoneBound__Carrier_Charcoal.gltf","assets/characters/hold/TrainingRifle_HoldStudy.gltf","assets/characters/v2/parts/06_Equipment_BoneBound__Uniform_Slate.gltf","assets/characters/v2/parts/07_Equipment_BoneBound__Matte_Polymer.gltf","assets/characters/v2/parts/08_Equipment_BoneBound.gltf","assets/characters/v2/parts/09_Equipment_BoneBound__Pants_Charcoal.gltf"]
static func find(node:Node,kind:String) -> Node:
    if node.is_class(kind):return node
    for child in node.get_children():
        var found:=find(child,kind)
        if found!=null:return found
    return null
static func scan(node:Node,result:Array) -> void:
    if node is MeshInstance3D:result.append(node)
    for child in node.get_children():scan(child,result)
static func make(parent:Node) -> Dictionary:
    var body:=Node3D.new();parent.add_child(body)
    var sk:Skeleton3D;var meshes:Array=[]
    for path:String in MODULES:
        var module:Node3D=load("res://"+path).instantiate();body.add_child(module)
        var players:=find(module,"AnimationPlayer")
        if players!=null:(players as AnimationPlayer).stop();players.free()
        if sk==null:sk=find(module,"Skeleton3D") as Skeleton3D;scan(module,meshes)
        else:
            var imported:Array=[];scan(module,imported)
            for mesh:MeshInstance3D in imported:
                mesh.reparent(sk,true);mesh.skeleton=mesh.get_path_to(sk);meshes.append(mesh)
            module.free()
    var cache:Dictionary={}
    for name:String in ["ready_idle","crouch_ready","kneel_hands_up","cuffed_idle"]:
        sample(sk,load("res://assets/characters/hold/"+name+".tres") as Animation,0)
        cache[name]=S.snapshot(sk)
    S.apply(sk,cache.ready_idle)
    return {"body":body,"sk":sk,"meshes":meshes,"cache":cache}
static func sample(sk:Skeleton3D,animation:Animation,time:float) -> void:
    sk.reset_bone_poses()
    for t in animation.get_track_count():
        var path:=animation.track_get_path(t)
        if path.get_subname_count()!=1:continue
        var bone:=sk.find_bone(path.get_subname(0))
        if bone<0:continue
        match animation.track_get_type(t):
            Animation.TYPE_POSITION_3D:sk.set_bone_pose_position(bone,animation.position_track_interpolate(t,time))
            Animation.TYPE_ROTATION_3D:sk.set_bone_pose_rotation(bone,animation.rotation_track_interpolate(t,time))
            Animation.TYPE_SCALE_3D:sk.set_bone_pose_scale(bone,animation.scale_track_interpolate(t,time))
    sk.force_update_all_bone_transforms()
static func contract() -> Dictionary:
    var j:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/characters/hold/prop-contract.json"))
    var m:Array=j.support_in_primary
    return {"support":Transform3D(Basis(Vector3(m[0][0],m[1][0],m[2][0]),Vector3(m[0][1],m[1][1],m[2][1]),Vector3(m[0][2],m[1][2],m[2][2])),Vector3(m[0][3],m[1][3],m[2][3])),"butt":Vector3(j.butt[0],j.butt[1],j.butt[2])}

static func bake_prop(sk:Skeleton3D,mesh:MeshInstance3D,bake_space:Transform3D=Transform3D.IDENTITY) -> ArrayMesh:
    # CPU skinning also works before rendering / on headless servers.
    var result:=ArrayMesh.new()
    for surface in mesh.mesh.get_surface_count():
        var arrays:=mesh.mesh.surface_get_arrays(surface)
        var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
        var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
        var bones:PackedInt32Array=arrays[Mesh.ARRAY_BONES]
        var weights:PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
        var influences:=bones.size()/vertices.size()
        for v in vertices.size():
            var point:=Vector3.ZERO;var normal:=Vector3.ZERO
            for k in int(influences):
                var index:int=v*int(influences)+k;var weight:=weights[index]
                if weight<=0.0:continue
                var bind:=bones[index]
                var bone:=mesh.skin.get_bind_bone(bind)
                if bone<0:bone=sk.find_bone(mesh.skin.get_bind_name(bind))
                var transform:=sk.get_bone_global_pose(bone)*mesh.skin.get_bind_pose(bind)
                point+=(transform*vertices[v])*weight
                if not normals.is_empty():normal+=transform.basis*normals[v]*weight
            vertices[v]=bake_space*point
            if not normals.is_empty():normals[v]=(bake_space.basis*normal).normalized()
        arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_NORMAL]=normals
        arrays[Mesh.ARRAY_BONES]=null;arrays[Mesh.ARRAY_WEIGHTS]=null;arrays[Mesh.ARRAY_TANGENT]=null
        result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return result
