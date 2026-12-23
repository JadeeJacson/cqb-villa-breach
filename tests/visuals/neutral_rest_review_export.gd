extends RefCounted
## CPU-only review export for the headless art scene, whose dummy renderer does
## not register Skin resources for MeshInstance3D's renderer-pose bake API.
## Reject ambiguous bind tables and verify the actual inverse binds by first
## reconstructing every vertex in rest pose. Never used by the game/animation.
static func bake(item: MeshInstance3D, sk: Skeleton3D) -> Dictionary:
    if item.skin == null:
        return {"ok":false,"error":"missing skin"}
    var poses: Array[Transform3D]=[]
    var rest_poses: Array[Transform3D]=[]
    var normal_poses: Array[Basis]=[]
    for i in item.skin.get_bind_count():
        var bone:=item.skin.get_bind_bone(i)
        if bone<0:
            bone=sk.find_bone(item.skin.get_bind_name(i))
        if bone<0 or bone>=sk.get_bone_count():
            return {"ok":false,"error":"unresolved bind"}
        var inverse:=item.skin.get_bind_pose(i)
        var transform:=sk.get_bone_global_pose(bone)*inverse
        poses.append(transform)
        rest_poses.append(sk.get_bone_global_rest(bone)*inverse)
        normal_poses.append(transform.basis.inverse().transposed())
    # This imported rig's rest-to-mesh bind-space correction is a half-turn
    # around Y, not necessarily identity. Every bind must agree on the same
    # correction; otherwise CPU export would not be a trustworthy review.
    var bind_reference: Transform3D=rest_poses[0]
    for rest_transform in rest_poses:
        if not rest_transform.is_equal_approx(bind_reference):
            return {"ok":false,"error":"inconsistent rest-to-mesh bind space"}
    var mesh:=ArrayMesh.new()
    var maximum_rest_error:=0.0
    for surface in item.mesh.get_surface_count():
        var a:=item.mesh.surface_get_arrays(surface)
        var pos: PackedVector3Array=a[Mesh.ARRAY_VERTEX]
        var norm: PackedVector3Array=a[Mesh.ARRAY_NORMAL]
        var bones: PackedInt32Array=a[Mesh.ARRAY_BONES]
        var weights: PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
        var tangent:=PackedFloat32Array()
        if a[Mesh.ARRAY_TANGENT]!=null:tangent=a[Mesh.ARRAY_TANGENT]
        if pos.is_empty() or norm.size()!=pos.size() or bones.size()!=weights.size() or bones.size()%pos.size()!=0:
            return {"ok":false,"error":"unsupported skinned surface"}
        var influences:=int(bones.size()/pos.size())
        if influences not in [4,8]:
            return {"ok":false,"error":"unexpected influences"}
        var p2:=PackedVector3Array()
        var n2:=PackedVector3Array()
        var t2:=PackedFloat32Array()
        for v in pos.size():
            var deformed:=Vector3.ZERO
            var rest:=Vector3.ZERO
            var normal:=Vector3.ZERO
            var tang:=Vector3.ZERO
            var weight_total:=0.0
            var original_tangent:=Vector3.ZERO
            if not tangent.is_empty():
                original_tangent=Vector3(tangent[v*4],tangent[v*4+1],tangent[v*4+2])
            for j in influences:
                var weight:=weights[v*influences+j]
                if weight<=0.0:continue
                var bind:=bones[v*influences+j]
                if bind<0 or bind>=poses.size():
                    return {"ok":false,"error":"invalid vertex bind"}
                weight_total+=weight
                deformed+=(poses[bind]*pos[v])*weight
                rest+=(rest_poses[bind]*pos[v])*weight
                normal+=(normal_poses[bind]*norm[v])*weight
                if not tangent.is_empty():tang+=(poses[bind].basis*original_tangent)*weight
            if absf(weight_total-1.0)>.01:
                return {"ok":false,"error":"weights outside unit contract"}
            maximum_rest_error=maxf(maximum_rest_error,(rest/weight_total).distance_to(bind_reference*pos[v]))
            p2.append(deformed/weight_total)
            var n:=normal.normalized()
            n2.append(n)
            if not tangent.is_empty():
                var t: Vector3=(tang-n*n.dot(tang)).normalized()
                t2.append_array(PackedFloat32Array([t.x,t.y,t.z,tangent[v*4+3]]))
        a[Mesh.ARRAY_VERTEX]=p2
        a[Mesh.ARRAY_NORMAL]=n2
        if not tangent.is_empty():a[Mesh.ARRAY_TANGENT]=t2
        a[Mesh.ARRAY_BONES]=null
        a[Mesh.ARRAY_WEIGHTS]=null
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
    if maximum_rest_error>.0001:
        return {"ok":false,"error":"rest reconstruction error %f"%maximum_rest_error}
    return {"ok":true,"mesh":mesh,"rest_error":maximum_rest_error}
