extends RefCounted
## Subtract the REAL existing upper door opening from a merged legacy handrail mesh.
## Do not hide whole joinery or touch any physical body/navigation/door state.
const APERTURE=AABB(Vector3(.68,3.418,-2.94),Vector3(1.44,2.144,.28))
static func _mix(a: Dictionary,b: Dictionary,t: float) -> Dictionary:
    var r: Dictionary={}
    for key in a:r[key]=a[key].lerp(b[key],t)
    return r
static func _split(poly: Array,axis: int,edge: float,sign: float,world: Transform3D) -> Array:
    var inside: Array=[]
    var outside: Array=[]
    if poly.is_empty():return [inside,outside]
    var previous: Dictionary=poly[-1]
    var pd: float=((world*previous.v)[axis]-edge)*sign
    for current in poly:
        var cd: float=((world*current.v)[axis]-edge)*sign
        if (pd<=0)!=(cd<=0):
            var cross:=_mix(previous,current,pd/(pd-cd))
            inside.append(cross);outside.append(cross)
        if cd<=0:inside.append(current)
        else:outside.append(current)
        previous=current;pd=cd
    return [inside,outside]
static func _subtract(triangle: Array,world: Transform3D) -> Array:
    var result: Array=[]
    var remaining: Array=triangle
    for axis in 3:
        for side in [-1.0,1.0]:
            var edge: float=APERTURE.position[axis] if side<0 else APERTURE.end[axis]
            var split:=_split(remaining,axis,edge,side,world)
            if split[1].size()>=3:result.append(split[1])
            remaining=split[0]
            if remaining.is_empty():return result
    return result
static func _clip(node: MeshInstance3D) -> Dictionary:
    var old: Mesh=node.mesh
    var replacement:=ArrayMesh.new()
    var removed:=0
    for surface in old.get_surface_count():
        var a:=old.surface_get_arrays(surface)
        var vertices: PackedVector3Array=a[Mesh.ARRAY_VERTEX]
        var indices: PackedInt32Array=a[Mesh.ARRAY_INDEX]
        var out_v:=PackedVector3Array();var out_n:=PackedVector3Array();var out_uv:=PackedVector2Array();var out_t:=PackedFloat32Array()
        var has_normal: bool=a[Mesh.ARRAY_NORMAL]!=null and not a[Mesh.ARRAY_NORMAL].is_empty()
        var has_uv: bool=a[Mesh.ARRAY_TEX_UV]!=null and not a[Mesh.ARRAY_TEX_UV].is_empty()
        var has_tangent: bool=a[Mesh.ARRAY_TANGENT]!=null and not a[Mesh.ARRAY_TANGENT].is_empty()
        var length: int=vertices.size() if indices.is_empty() else indices.size()
        for i in range(0,length,3):
            var tri: Array=[]
            for corner in 3:
                var j: int=i+corner if indices.is_empty() else indices[i+corner]
                var v: Dictionary={"v":vertices[j]}
                if has_normal:v.n=a[Mesh.ARRAY_NORMAL][j]
                if has_uv:v.uv=a[Mesh.ARRAY_TEX_UV][j]
                if has_tangent:v.t=Vector4(a[Mesh.ARRAY_TANGENT][j*4],a[Mesh.ARRAY_TANGENT][j*4+1],a[Mesh.ARRAY_TANGENT][j*4+2],a[Mesh.ARRAY_TANGENT][j*4+3])
                tri.append(v)
            var bb:=AABB(node.global_transform*tri[0].v,Vector3.ZERO).expand(node.global_transform*tri[1].v).expand(node.global_transform*tri[2].v)
            var polygons: Array=[tri]
            if bb.intersects(APERTURE):
                polygons=_subtract(tri,node.global_transform)
                removed+=1
            for poly in polygons:
                for j in range(1,poly.size()-1):
                    for v in [poly[0],poly[j],poly[j+1]]:
                        out_v.append(v.v)
                        if has_normal:out_n.append(v.n.normalized())
                        if has_uv:out_uv.append(v.uv)
                        if has_tangent:out_t.append_array(PackedFloat32Array([v.t.x,v.t.y,v.t.z,v.t.w]))
        var output: Array=[];output.resize(Mesh.ARRAY_MAX)
        output[Mesh.ARRAY_VERTEX]=out_v
        if has_normal:output[Mesh.ARRAY_NORMAL]=out_n
        if has_uv:output[Mesh.ARRAY_TEX_UV]=out_uv
        if has_tangent:output[Mesh.ARRAY_TANGENT]=out_t
        replacement.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,output)
        replacement.surface_set_material(surface,old.surface_get_material(surface))
    if removed>0:node.mesh=replacement
    return {"mesh":node,"original":old,"removed_triangles":removed}
static func apply(s: Dictionary) -> Dictionary:
    var changed: Array=[];var removed:=0
    for path in ["joinery/joinery__VL_Walnut","joinery/joinery__VL_BlackMetal"]:
        var node: MeshInstance3D=s.visual.get_node(path)
        var row:=_clip(node)
        if row.removed_triangles>0:changed.append(row);removed+=row.removed_triangles
    return {"meshes":changed.size(),"removed_triangles":removed,"new_colliders":0,"aperture":APERTURE,"changed":changed}
