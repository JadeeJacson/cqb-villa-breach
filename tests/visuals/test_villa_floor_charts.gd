extends Node3D
const Builder:=preload("res://scripts/world/villa_living_builder.gd")
const TILE:=3.2
const ANCHORS:={
    "FloorLiving":Vector2(-4,1),"FloorDining":Vector2(-4,1),
    "FloorEntry":Vector2(-2,6.5),"FloorGallery":Vector2(-2,6.5),"FloorLower":Vector2(-2,6.5),
    "FloorUpperGallery":Vector2(3,-3.9),"FloorUpper":Vector2(3,-3.9),
}
const EDGES:=[
    ["FloorLiving","FloorDining",Vector2(0,.5)],
    ["FloorEntry","FloorGallery",Vector2(0,6.5)],
    ["FloorGallery","FloorLower",Vector2(6,6)],
    ["FloorUpperGallery","FloorUpper",Vector2(6,-3.9)],
]
var checks:=0
var failed:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:failed+=1;print("FLOOR_CHART_FAIL ",label)
func _ready()->void:run.call_deferred()

# Work from actual top triangles, not their (formerly tilted) vertex normals.
func top_data(item:MeshInstance3D)->Dictionary:
    var arrays:=item.mesh.surface_get_arrays(0)
    var xyz:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
    var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var tangents:PackedFloat32Array=arrays[Mesh.ARRAY_TANGENT]
    var idx:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
    var top:=item.mesh.get_aabb().end.y
    var vertices:Dictionary={}
    var tris:=0
    for i in range(0,idx.size(),3):
        var face:=[idx[i],idx[i+1],idx[i+2]]
        if not face.all(func(j):return absf(xyz[j].y-top)<.0001):continue
        tris+=1
        for j in face:vertices[j]=true
    var phase:=Vector2.ZERO;var amin:=1.0;var consistent:=true
    var tangent_ok:=not tangents.is_empty()
    for j:int in vertices:
        var p:=item.to_global(xyz[j])
        var desired:=Vector2(p.x,p.z)/TILE
        var next_phase:=uv[j]-desired
        if j==vertices.keys()[0]:phase=next_phase
        consistent=consistent and phase.distance_to(next_phase)<.00025
        amin=minf(amin,(item.global_basis*normals[j]).normalized().dot(Vector3.UP))
        if tangent_ok:
            var t:=Vector3(tangents[j*4],tangents[j*4+1],tangents[j*4+2]).normalized()
            tangent_ok=absf(t.dot(Vector3.RIGHT))>.9999 and absf(t.dot(Vector3.UP))<.00025
    return {"phase":phase,"count":vertices.size(),"triangles":tris,"consistent":consistent,"normal_min":amin,"tangent_ok":tangent_ok}

func export_floors(floors:Dictionary,path:String)->Error:
    var group:=Node3D.new();group.name="NativeVillaFloors";add_child(group)
    for name:String in floors:
        var src:MeshInstance3D=floors[name].mesh_node
        var mesh:=MeshInstance3D.new()
        mesh.name=src.name;mesh.mesh=src.mesh
        group.add_child(mesh);mesh.global_transform=src.global_transform
        mesh.set_surface_override_material(0,src.get_active_material(0))
    var doc:=GLTFDocument.new();var state:=GLTFState.new()
    var err:=doc.append_from_scene(group,state)
    if err==OK:err=doc.write_to_filesystem(state,path)
    group.free()
    return err

func run()->void:
    var built:=Builder.create_backdrop(self)
    ck(built.ok,"actual furnished villa visual assembly")
    if not built.ok:finish();return
    var root:Node3D=built.root
    var materials:Dictionary={}
    var floors:Dictionary={}
    for name:String in ANCHORS:
        var mesh:=root.find_child("surfaces__"+name,true,false) as MeshInstance3D
        ck(mesh!=null and mesh.mesh.get_surface_count()==1,name+" actual single-surface floor")
        if mesh==null:continue
        ck(mesh.mesh.surface_get_array_index_len(0)==36,name+" same 12 triangles")
        var m:=mesh.get_active_material(0) as StandardMaterial3D
        if m!=null and not materials.has(m.resource_name):materials[m.resource_name]=m
        ck(m!=null and materials[m.resource_name]==m and m.albedo_texture!=null and m.normal_texture!=null and m.roughness_texture!=null and m.texture_repeat,name+" reused PBR not additional material")
        var top:=top_data(mesh);top.mesh_node=mesh
        var expected:Vector2=Vector2(0,1)-ANCHORS[name]/TILE
        ck(top.count==4 and top.triangles==2 and top.consistent,name+" retained regular two-triangle top chart")
        ck(top.phase.distance_to(expected)<.00025,name+" shared installation origin")
        ck(top.normal_min>.999999 and top.tangent_ok,name+" planar light frame")
        floors[name]=top
        print("FLOOR_CHART ",name," phase=",top.phase," normal_tilt_deg=",rad_to_deg(acos(clampf(top.normal_min,-1,1))))
    ck(materials.keys().size()==2,"original two shared floor PBR materials")
    for seam in EDGES:
        if not floors.has(seam[0]) or not floors.has(seam[1]):
            ck(false,"missing floor at boundary");continue
        var left:Dictionary=floors[seam[0]];var right:Dictionary=floors[seam[1]]
        var delta:Vector2=left.phase-right.phase
        var wrapped:=Vector2(wrapf(delta.x,-.5,.5),wrapf(delta.y,-.5,.5))
        ck(wrapped.length()<.00025,"%s / %s continuous same material crossing"%[seam[0],seam[1]])
        print("FLOOR_SEAM ",seam[0]," / ",seam[1]," wrapped_cycles=",wrapped.length())
    var args:=OS.get_cmdline_user_args()
    if args.size()==1:
        ck(export_floors(floors,args[0].path_join("floors.glb"))==OK,"native production floor export")
    finish()
func finish()->void:
    print("[VILLA-FLOOR-CHARTS] checks=%d failed=%d"%[checks,failed])
    get_tree().quit(int(failed>0))
