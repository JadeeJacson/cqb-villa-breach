extends RefCounted
## Tailored local planar charts for selected upholstered props.
## Meshes can be shared by repeated panels; fabric colors/seed stay per prop.
const G := preload("res://scripts/props/props_geo.gd")
const TILE_METERS := .24
const MAX_CACHED_PANELS := 64
static var _panels:Dictionary = {}

static func _uv(v:Vector3,n:Vector3)->Vector2:
    var m:=n.abs()
    if m.y>=m.x and m.y>=m.z:return Vector2(v.x,v.z*signf(n.y))
    if m.x>=m.z:return Vector2(v.z*signf(n.x),v.y)
    return Vector2(v.x*signf(-n.z),v.y)

static func panel(size:Vector3,power:float,mat:StandardMaterial3D,pos:Vector3,segments:int)->MeshInstance3D:
    var scale_uv:=Vector2(mat.uv1_scale.x,mat.uv1_scale.y)
    var key:=[size,power,segments,scale_uv]
    if not _panels.has(key):
        var original:=G.rounded_box(size,power,null,Vector3.ZERO,segments)
        var a:=original.mesh.surface_get_arrays(0)
        var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
        # The rounded-box utility emits one unindexed triangle stream. Pick
        # one plane for all three corners, keeping the upper cloth continuous.
        var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
        for i in range(0,vertices.size(),3):
            var normal:=(vertices[i+2]-vertices[i]).cross(vertices[i+1]-vertices[i])
            for k in 3:uv[i+k]=_uv(vertices[i+k],normal)/(TILE_METERS*scale_uv)
        a[Mesh.ARRAY_TEX_UV]=uv
        # Tangent-space weave must follow the new panels too.
        var mesh:=ArrayMesh.new()
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
        mesh.regen_normal_maps()
        # Nonstandard furniture widths must not keep every old mesh alive
        # for the remainder of the session. Existing instances retain theirs.
        if _panels.size() >= MAX_CACHED_PANELS:
            _panels.erase(_panels.keys()[0])
        _panels[key]=mesh
        original.free()
    return G.node(_panels[key],mat,pos)
